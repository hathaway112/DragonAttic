import AppKit

// Coordinates are in points. AppKit rounds a nonactivating panel to whole points,
// while the camera housing can begin half a point into that panel on Retina.
struct Anchor {
    let middle, edge, top, width, scale: CGFloat
    var band: CGFloat { top - edge }
    var hasCutout: Bool { band > 0 }
    var hardware: NSRect { NSRect(x: middle-width/2, y: edge, width: width, height: band) }

    init(middle: CGFloat, edge: CGFloat, width: CGFloat, band: CGFloat, scale: CGFloat) {
        let pixels = max(1,scale)
        func snap(_ x: CGFloat) -> CGFloat { (x * pixels).rounded() / pixels }
        let left = snap(middle-width/2), right = snap(middle+width/2)
        self.scale = pixels
        self.middle = (left+right)/2
        self.width = right-left
        self.edge = snap(edge)
        self.top = snap(edge+band)
    }

    init(_ screen: NSScreen) {
        let frame = screen.frame
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
           right.minX-left.maxX > 60, screen.safeAreaInsets.top > 0 {
            let depth=screen.safeAreaInsets.top
            self.init(middle:(left.maxX+right.minX)/2,edge:frame.maxY-depth,
                      width:right.minX-left.maxX,band:depth,scale:screen.backingScaleFactor)
        } else {
            // On a display without a cutout, leave the entire menu bar free.
            self.init(middle:frame.midX,edge:min(frame.maxY-22,screen.visibleFrame.maxY)-4,
                      width:174,band:0,scale:screen.backingScaleFactor)
        }
    }

    func pose(_ shape:Shape) -> IslandPose {
        let expanded=max(230,width+52)
        switch shape {
        case .tiny: return IslandPose(span:width, depth:8, crown:width, curve:8, detail:0, small:1, room:0)
        case .tucked: return IslandPose(span:width, depth:38, crown:width, curve:22, detail:0, small:0, room:0)
        case .peek: return IslandPose(span:expanded, depth:58, crown:expanded, curve:27, detail:1, small:0, room:0)
        case .room: return IslandPose(span:468, depth:hasCutout ? 392:386, crown:width, curve:36, detail:0, small:0, room:1)
        }
    }
    func bounds(_ p:IslandPose) -> CGRect {
        CGRect(x:middle-p.span/2,y:edge-p.depth,width:p.span,height:band+p.depth)
    }
    func rect(_ s:Shape)->CGRect { bounds(pose(s)).integral }
    // Keep a single stable coordinate space, including when reversing a
    // transition. WindowServer can otherwise move an old backing store for a
    // refresh before a resized panel's new pixels arrive.
    var surface:CGRect { rect(.room).union(rect(.peek)) }
    func outline(_ p:IslandPose, in frame:CGRect) -> CGPath {
        p.path(at: CGPoint(x:middle-frame.minX,y:edge-frame.minY), band:band, scale:scale)
    }
}

// The upper portion is ink, never content. Both sides start at the bezel.
// All widths, content positions and hit testing are driven by the same pose.
struct IslandPose {
    var span,depth,crown,curve,detail,small,room: CGFloat

    func mix(_ rhs:IslandPose,_ t:CGFloat,_ fade:CGFloat)->IslandPose {
        func f(_ a:CGFloat,_ b:CGFloat)->CGFloat {a+(b-a)*t}
        func z(_ a:CGFloat,_ b:CGFloat)->CGFloat {a+(b-a)*fade}
        return IslandPose(span:f(span,rhs.span),depth:f(depth,rhs.depth),crown:f(crown,rhs.crown),
                          curve:f(curve,rhs.curve),detail:z(detail,rhs.detail),
                          small:z(small,rhs.small),room:z(room,rhs.room))
    }

    func path(at center:CGPoint, band:CGFloat, scale:CGFloat)->CGPath {
        let path=CGMutablePath()
        func snap(_ x:CGFloat)->CGFloat { (x*scale).rounded()/scale }
        let left=snap(center.x-span/2), right=snap(center.x+span/2)
        let roof=snap(center.y+band), bottom=snap(center.y-depth)
        let x1=snap(center.x-crown/2), x2=snap(center.x+crown/2)
        let wing=max(0,(span-crown)*0.5)
        // Only the full room fans out under the menu bar. Reserve all side controls.
        let bridge = band > 0 ? min(6,wing*0.3, 6*room) : 0
        let shoulder=center.y-bridge
        let upper = band > 0 ? min(32, max(0,wing-bridge),32*room) : min(depth/2,curve)
        let radius = max(0,min(curve,(right-left)/2,shoulder-bottom-upper))
        let yTop=band>0 ? shoulder:roof
        func line(_ x:CGFloat,_ y:CGFloat){path.addLine(to:CGPoint(x:x,y:y))}
        func arc(_ x1:CGFloat,_ y1:CGFloat,_ x2:CGFloat,_ y2:CGFloat,_ x:CGFloat,_ y:CGFloat){
            path.addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:x1,y:y1),control2:CGPoint(x:x2,y:y2))
        }
        // Two symmetric cubics per corner meet the straight runs at zero curvature.
        // a and b are the unit vectors from the corner along its two edges.
        func corner(_ x:CGFloat,_ y:CGFloat,_ ax:CGFloat,_ ay:CGFloat,_ bx:CGFloat,_ by:CGFloat,_ r:CGFloat) {
            line(x+ax*r,y+ay*r)
            guard r>0 else {return}
            let a=0.56*r, b=0.36*r, m=0.18*r
            arc(x+ax*a,y+ay*a, x+ax*b,y+ay*b, x+(ax+bx)*m,y+(ay+by)*m)
            arc(x+bx*b,y+by*b, x+bx*a,y+by*a, x+bx*r,y+by*r)
        }
        if band>0 {
            path.move(to:CGPoint(x:x1,y:roof)); line(x2,roof); line(x2,center.y)
            if bridge>0 {
                arc(x2,center.y-0.6*bridge,x2+0.4*bridge,shoulder,x2+bridge,shoulder)
            }
        } else {
            path.move(to:CGPoint(x:left+upper,y:roof))
        }
        corner(right,yTop,-1,0,0,-1,upper)
        corner(right,bottom,0,1,-1,0,radius)
        corner(left,bottom,1,0,0,1,radius)
        corner(left,yTop,0,-1,1,0,upper)
        if band>0 {
            line(x1-bridge,shoulder)
            if bridge>0 {arc(x1-0.4*bridge,shoulder,x1,center.y-0.6*bridge,x1,center.y)}
        }
        path.closeSubpath()
        return path
    }
}

struct IslandMotion {
    let from: IslandPose
    let to: IslandPose
    let start:Double
    let duration:Double

    init(from:IslandPose,to:IslandPose,start:Double,animated:Bool) {
        self.from=from;self.to=to;self.start=start
        let distance=abs(from.depth-to.depth)
        duration=animated ? (distance>110 ? 0.38:(to.depth>from.depth ? 0.29:0.255)) : 0
    }
    func progress(at time:Double)->Double {
        duration>0 ? max(0,min(1,(time-start)/duration)) : 1
    }
    func value(at time:Double)->IslandPose {
        let x=progress(at:time)
        if x>=1 {return to}
        if x<=0 {return from}
        // Normalized damped spring, sampled up to its first rest. Never undershoot
        // the sensor width and never overshoot onto a menu extra.
        let decay=4.25
        let theta=Double.pi*x
        let shape=(1-exp(-decay*x)*(cos(theta)+decay/Double.pi*sin(theta)))/(1+exp(-decay))
        let soft=shape*shape*(3-2*shape)
        return from.mix(to,CGFloat(shape),CGFloat(soft))
    }
}
