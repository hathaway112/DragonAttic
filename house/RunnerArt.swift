import AppKit

extension AtticArt {
    static func shoeOffset(_ p:RunnerPose)->CGFloat {
        if p.row==4 {return [7,26,41,26,7][p.cell]}
        guard p.running else {return 7}
        let right=p.row==1
        let soles:[CGFloat]=right ? [19,7,7,9,15,7,7,22]:[11,12,9,15,12,11,7,8]
        let centres:[CGFloat]=right ? [98,91,100,100,98,93,97,100]:[95,89,96,103,95,88,98,100]
        let wave=sin(.pi*p.stride/4)
        let height:CGFloat=83+10*wave*wave
        return min(soles[p.cell],centres[p.cell]-height)
    }

    // The soft shadow is constant in character space. Cache each used
    // frame once, instead of re-blurring its alpha channel every refresh.
    private func litFrame(_ p:RunnerPose)->CGImage? {
        let key=p.row*8+p.cell
        if let frame=litFrames[key] {return frame}
        guard let paper=CGContext(data:nil,width:232,height:248,bitsPerComponent:8,bytesPerRow:0,
                                  space:CGColorSpace(name:CGColorSpace.sRGB)!,
                                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {return nil}
        paper.setShadow(offset:CGSize(width:0,height:-3.5),blur:8.8,color:ink(0x231739,0.34).cgColor)
        paper.draw(sprites[p.row][p.cell],in:CGRect(x:20,y:20,width:192,height:208))
        if let frame=paper.makeImage() {litFrames[key]=frame;return frame}
        return nil
    }
    // Prime the running, jump, greeting and two turning poses before showing
    // a window. A new pose never starts an expensive blur on a display tick.
    func prepareRunner() {
        for r in [4,1,2,3,9,10] {
            for j in sprites[r].indices where r<9 || j==3 {
                _=litFrame(RunnerPose(foot:.zero,row:r,cell:j))
            }
        }
    }
    // Input and output are in global AppKit coordinates, so the playback in
    // the demo, the live overlay, and the animation tests share one renderer.
    func drawRunner(_ trip:RooftopTrip,in c:CGContext) {
        guard !trip.done else {return}
        let p=trip.pose,stage=trip.course,g=stage.gate,k=stage.scale,t=trip.age
        c.saveGState()
        defer {c.restoreGState()}
        c.clip(to:stage.field.insetBy(dx:-3,dy:0))
        c.interpolationQuality = .high
        func star(_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
            guard size>0.01 else {return}
            c.setFillColor(color.cgColor)
            c.move(to:CGPoint(x:x,y:y+1.32*size))
            let m=CGPoint(x:x,y:y)
            for d in [(1,0),(0,-1),(-1,0),(0,1)] {
                c.addQuadCurve(to:CGPoint(x:x+CGFloat(d.0)*size,y:y+CGFloat(d.1)*size*1.32),control:m)
            }
            c.fillPath()
        }
        func line(_ from:CGPoint,_ end:CGPoint,_ width:CGFloat,_ color:NSColor) {
            c.setLineCap(.round);c.setLineWidth(width);c.setStrokeColor(color.cgColor)
            c.move(to:from);c.addLine(to:end);c.strokePath()
        }
        // A short, tapered trace records the real path through the air.
        let trace=trip.trail
        if trace.count>1 {
            for i in 1..<trace.count {
                let strength=max(0,1-(t-trace[i].time)/0.13)
                let old=trace[i-1].point,pt=trace[i].point
                if hypot(pt.x-p.foot.x,pt.y-p.foot.y)>98*k {continue}
                let a=strength*(0.32+p.air*0.36)
                line(old,pt,(2+5*strength)*k,ink(0xa678ef,a*0.56))
                line(old,pt,(0.7+1.5*strength)*k,ink(0xffedcb,a))
                let seed=Int(trace[i].time*48)
                if seed%3==0 {
                    star(pt.x,pt.y+sin(CGFloat(seed))*9*k,(2.4+1.6*strength)*k,ink(0xffdea6,strength))
                }
            }
        }
        let drawUnit=k*78/181
        let foot=p.foot,angle=p.angle
        func local(_ x:CGFloat,_ y:CGFloat)->CGPoint {
            CGPoint(x:foot.x+k*(x*cos(angle)-y*sin(angle)),y:foot.y+k*(x*sin(angle)+y*cos(angle)))
        }
        c.saveGState()
        c.translateBy(x:foot.x,y:foot.y)
        c.rotate(by:angle)
        if p.contact>0 {
            c.setFillColor(ink(0x271d49,0.18*p.contact).cgColor)
            c.fillEllipse(in:CGRect(x:-21*k,y:-1.7*k,width:42*k,height:4.3*k))
            line(CGPoint(x:-17*k,y:0.5),CGPoint(x:17*k,y:0.5),1.3*k,ink(0xc3a1f9,0.58*p.contact))
        }
        if p.impact>=0 {
            let progress=min(1,p.impact/0.31)
            for i in 0..<8 {
                let sign:CGFloat=i%2==0 ? -1:1
                let distance=(10+CGFloat(i%4)*3+(21+CGFloat(i%3)*6)*progress)*k
                let rise=(3+sin(progress * .pi)*(5+CGFloat(i%3)*6))*k
                let color=ink(i%3==0 ? 0xffcf79:0xc292ff,1-progress)
                star(sign*distance,rise,(i%3==0 ? 5:3.5)*k*(1-progress),color)
            }
        }
        // Compensate for the atlas' baked-in vertical offsets. The silhouette
        // centre now follows a continuous stride, with toes above the rail.
        let base=Self.shoeOffset(p)
        let lit=litFrame(p)
        let padding:CGFloat=lit == nil ? 0:20
        let frame=lit ?? sprites[p.row][p.cell]
        c.interpolationQuality = .medium
        c.draw(frame,in:CGRect(x:-(96+padding)*drawUnit,y:-(base+padding)*drawUnit,
                               width:CGFloat(frame.width)*drawUnit,height:CGFloat(frame.height)*drawUnit))
        c.restoreGState()
        // The ribbon passes outside her horns, curves in along the sleeve
        // and ends at the glove. Its upper end reels in on release.
        if p.grip>0 {
            for s:CGFloat in [-1,1] {
                let hand=local(s*(p.cell==3 ? 18.7:17.9),p.cell==3 ? 31.2:31.7)
                let start=CGPoint(x:g.x+30*s*k,y:g.y+2)
                let end=CGPoint(x:start.x+(hand.x-start.x)*p.grip,y:start.y+(hand.y-start.y)*p.grip)
                let drop=start.y-end.y
                if drop<0.2 {continue}
                let pull=sin(t*7+s)*min(1,drop/55)
                let bend=CGPoint(x:start.x+s*min(7*k,drop*0.25)+pull*2*k,y:end.y+drop*0.26)
                for (width,color) in [(2.65,ink(0x58447e,0.85)),(1.55,ink(0xdccaff)),(0.65,ink(0xfff3d7))] {
                    c.setLineCap(.round);c.setLineWidth(width*k);c.setStrokeColor(color.cgColor)
                    c.move(to:start);c.addQuadCurve(to:end,control:bend);c.strokePath()
                }
                let phase:CGFloat=0.18+0.035*pull
                let l=1-phase
                let knot=CGPoint(x:start.x*l*l+2*phase*l*bend.x+end.x*phase*phase,
                                 y:start.y*l*l+2*phase*l*bend.y+end.y*phase*phase)
                star(knot.x,knot.y,4*k,ink(0x8161be,0.9))
                star(knot.x,knot.y,3*k,cream)
                if p.grip>0.95 {star(hand.x,hand.y,2.8*k,cream)}
            }
        }
    }
}
