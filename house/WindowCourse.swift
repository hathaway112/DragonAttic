import AppKit

// Gameplay uses global AppKit points throughout. WindowServer gives rectangles
// in global Quartz points, with y increasing down from the PRIMARY display.
struct PlayWindow: Equatable {
    let id: CGWindowID
    var box: CGRect

    static func appKitRect(_ quartz:CGRect, primaryTop:CGFloat)->CGRect {
        CGRect(x:quartz.minX,y:primaryTop-quartz.maxY,width:quartz.width,height:quartz.height)
    }
    static func read(primaryTop:CGFloat, excluding pid:pid_t=ProcessInfo.processInfo.processIdentifier)->[PlayWindow] {
        guard let rows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],
                                                  kCGNullWindowID) as? [[String:Any]] else {return []}
        // Front to back. Do not examine window titles, owners' names or images.
        return rows.compactMap { w -> PlayWindow? in
            guard w[kCGWindowLayer as String] as? Int == 0,
                  w[kCGWindowOwnerPID as String] as? pid_t != pid,
                  (w[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0.15,
                  let id=w[kCGWindowNumber as String] as? CGWindowID,
                  let b=w[kCGWindowBounds as String] as? [String:CGFloat],
                  let x=b["X"],let y=b["Y"],let width=b["Width"],let height=b["Height"],
                  width>=34,height>=22 else {return nil}
            let box=appKitRect(CGRect(x:x,y:y,width:width,height:height),primaryTop:primaryTop)
            return PlayWindow(id:id,box:box)
        }
    }
}

struct Rail: Equatable {
    enum Edge: String {case top, bottom, left, right, floor}
    let id: CGWindowID
    let edge: Edge
    var lo,hi,base: CGFloat
    var wall: Bool {edge == .left || edge == .right}
    var angle:CGFloat {edge == .left ? -.pi/2:edge == .right ? .pi/2:0}
    var length:CGFloat {hi-lo}
    func point(_ position:CGFloat)->CGPoint {
        let value=min(hi,max(lo,position))
        return wall ? CGPoint(x:base,y:value):CGPoint(x:value,y:base)
    }
    func coordinate(_ p:CGPoint)->CGFloat {wall ? p.y:p.x}
    func gap(_ p:CGPoint)->CGFloat {let a=point(coordinate(p));return hypot(p.x-a.x,p.y-a.y)}
    func sameSide(as other:Rail)->Bool {id==other.id && edge==other.edge}
}

struct WindowCourse {
    let field:CGRect
    let gate:CGPoint
    let scale:CGFloat
    let floor:Rail
    var height:CGFloat {78*scale}
    var hang:CGPoint {CGPoint(x:gate.x,y:gate.y-99*scale)}

    init(visible:CGRect,anchor:Anchor) {
        let roof=anchor.bounds(anchor.pose(.tiny)).minY
        let bottom=visible.minY+1
        let box=CGRect(x:visible.minX+3,y:bottom,width:visible.width-6,height:roof-bottom)
        let k=min(1,max(0.52,min(box.height/480,box.width/690)))
        field=box;scale=k
        gate=CGPoint(x:anchor.middle,y:roof)
        floor=Rail(id:0,edge:.floor,lo:box.minX+45*k,hi:box.maxX-45*k,base:bottom)
    }
    // A visible line alone isn't enough. Also reserve the space the head and
    // tail need above it, then subtract the windows in front, splitting runs.
    func rails(_ windows:[PlayWindow])->[Rail] {
        var front=[CGRect](),result=[Rail]()
        let k=scale, radius=37*k
        for w in windows {
            let b=w.box
            let visible=b.intersection(field)
            if visible.isNull || visible.width<12 || visible.height<8 {continue}
            defer {front.append(visible)}
            if b.width<112*k || b.height<60*k {continue}
            func append(_ edge:Rail.Edge,_ low:CGFloat,_ high:CGFloat,_ base:CGFloat,_ wall:Bool) {
                guard high-low>=64*k else {return}
                var ranges=[(low,high)]
                for cover in front {
                    let intersects:Bool
                    if wall {
                        let far=base+(edge == .left ? 1 : -1)*(height+5)
                        intersects=cover.minX<max(base,far)+2 && cover.maxX>min(base,far)-2
                    } else {
                        intersects=cover.minY<base+height+5 && cover.maxY>base-2
                    }
                    if !intersects {continue}
                    let a=(wall ? cover.minY:cover.minX)-radius
                    let z=(wall ? cover.maxY:cover.maxX)+radius
                    var next=[(CGFloat,CGFloat)]()
                    for (l,r) in ranges {
                        if a>=r || z<=l {next.append((l,r));continue}
                        if a-l>=64*k {next.append((l,a))}
                        if r-z>=64*k {next.append((z,r))}
                    }
                    ranges=next
                    if ranges.isEmpty {break}
                }
                for (l,r) in ranges {
                    result.append(Rail(id:w.id,edge:edge,lo:l,hi:r,base:base))
                }
            }
            let lo=max(b.minX+25*k,floor.lo),hi=min(b.maxX-25*k,floor.hi)
            let before=result.count
            if b.maxY>=field.minY && b.maxY<=gate.y-height-10*k {
                append(.top,lo,hi,b.maxY,false)
            }
            // A maximized or tiled window has no headroom. Use its sill and the
            // inside edges, keeping shoes on the frame and the face on screen.
            if result.count==before && b.minY>field.minY-9*k && b.minY<gate.y-height-10*k {
                append(.bottom,lo,hi,max(field.minY,b.minY),false)
            }
            let low=max(b.minY+45*k,field.minY+46*k)
            let high=min(b.maxY-45*k,gate.y-94*k)
            if high-low>=106*k {
                if b.minX>=field.minX-4 && b.minX<=field.maxX-height-5 {
                    append(.left,low,high,max(field.minX,b.minX)+1,true)
                }
                if b.maxX<=field.maxX+4 && b.maxX>=field.minX+height+5 {
                    append(.right,low,high,min(field.maxX,b.maxX)-1,true)
                }
            }
        }
        if result.isEmpty || result.allSatisfy({$0.wall}) {result.append(floor)}
        return result
    }
}
