import AppKit

/// An idle house only keeps one coarse pointer position. An invitation needs
/// a recent move and a pause, so an unattended desktop does not start a game.
struct CursorInvitation {
    private var last:CGPoint?
    private var moved:Double?
    private(set) var next:Double=360
    mutating func postpone(_ now:Double,delay:Double=Double.random(in:360...600)) {
        next=now+delay
        last=nil;moved=nil
    }
    mutating func ready(_ point:CGPoint?,at t:Double,eligible:Bool)->Bool {
        guard eligible,t>=next,let p=point else {
            moved=nil;last=nil;return false
        }
        guard let old=last else {last=p;return false}
        if hypot(p.x-old.x,p.y-old.y)>6 {
            last=p;moved=t
            return false
        }
        guard let moved else {return false}
        return t-moved>1.25 && t-moved<5
    }
}

/// A damped angular spring. Positions are in screen points and time is in
/// seconds. Both a supporting window and the tip of a pointer can be pivots.
struct Sway {
    private(set) var angle:CGFloat = 0
    private var velocity:CGFloat = 0
    mutating func reset(_ initial:CGFloat = 0) {
        angle=initial
        velocity=0
    }
    mutating func step(_ dt:CGFloat, toward target:CGFloat, hanging:Bool) {
        // The caller subdivides long display ticks into steps of at most 1/120 s.
        let frequency:CGFloat=hanging ? 14:22
        let damping:CGFloat=hanging ? 0.42:0.51
        velocity += ((target-angle)*frequency*frequency-2*damping*frequency*velocity)*dt
        angle += velocity*dt
        let limit:CGFloat=hanging ? 0.72:0.35
        if abs(angle)>limit {
            angle=angle<0 ? -limit:limit
            velocity *= 0.2
        }
    }
}

/// Retain a very short stroke history only while her hands are on the cursor.
/// A long straight movement, pointer jitter and one sudden warp are not shakes.
struct ShakeGesture {
    private var samples:[(t:CGFloat,point:CGPoint)] = []
    private var previous:(t:CGFloat,velocity:CGVector)?
    mutating func observe(_ point:CGPoint, at t:CGFloat, scale:CGFloat)->CGVector? {
        if let last=samples.last {
            guard t>last.t else {return nil}
            let step=hypot(point.x-last.point.x,point.y-last.point.y)
            if t-last.t>0.10 || step>max(190*scale,(t-last.t)*7800*scale) {
                self=ShakeGesture()
            }
        }
        samples.removeAll{t-$0.t>0.145}
        samples.append((t,point))
        if let prev=previous,t-prev.t>0.24 {previous=nil}
        // Look for two fast strokes with a substantial reversal. Prefer the
        // shortest qualifying interval so the throw retains the final direction.
        for old in samples.reversed() {
            let elapsed=t-old.t
            if elapsed<0.018 {continue}
            let dx=point.x-old.point.x,dy=point.y-old.point.y
            let length=hypot(dx,dy)
            guard length>=40*scale,length/elapsed>=535*scale else {continue}
            let v=CGVector(dx:dx/elapsed,dy:dy/elapsed)
            if let prev=previous {
                let w=prev.velocity
                let dot=(w.dx*dx+w.dy*dy)/(hypot(w.dx,w.dy)*length)
                if dot < -0.55 {
                    self=ShakeGesture()
                    return v
                }
                if dot<0.3 {continue}
            }
            previous=(t,v)
            break
        }
        return nil
    }
}

/// Detect a fast pull even when the movement arrives as multiple small
/// WindowServer samples. A resize or a change of an occluding window should
/// never supply an artificial sideways impulse.
struct SupportMotion {
    private var origin:CGPoint?
    private var last:CGPoint?
    private var started:CGFloat = 0
    private var lastTime:CGFloat = 0

    mutating func reset(to box:CGRect?, at t:CGFloat) {
        origin=box?.origin
        last=origin
        started=t
        lastTime=t
    }
    mutating func pulled(from old:CGRect?, to box:CGRect?, at t:CGFloat, scale k:CGFloat)->Bool {
        guard let box, let old,box.size==old.size else {
            reset(to:box,at:t)
            return false
        }
        guard old.origin != box.origin else {return false}
        let dt=t-lastTime
        if origin==nil || t-started>0.16 || dt>0.095 {
            origin=old.origin
            started=t-min(0.045,max(0.008,dt))
        }
        let dx=box.minX-(last?.x ?? old.minX),dy=box.minY-(last?.y ?? old.minY)
        let x=box.minX-(origin?.x ?? old.minX),y=box.minY-(origin?.y ?? old.minY)
        let elapsed=max(1.0/120,t-started)
        let distance=hypot(x,y)
        last=box.origin
        lastTime=t
        return hypot(dx,dy)>116*k || dy < -72*k ||
            (distance>97*k && distance/elapsed>1020*k) || (y < -63*k && -y/elapsed>780*k)
    }
}

/// One-way ledges only catch descending feet. Test the whole segment, so a
/// fast throw can't pass through a narrow sill between two display refreshes.
struct FreeFlight {
    var position:CGPoint
    var velocity:CGVector
    var bounced=false
    var thrown=false

    static func toss(_ start:CGPoint,stroke:CGVector,scale k:CGFloat)->FreeFlight {
        let vx=min(1120*k,max(-1120*k,stroke.dx*0.62))
        let vy=min(825*k,max(-665*k,stroke.dy*0.51+450*k))
        return FreeFlight(position:start,velocity:CGVector(dx:vx,dy:vy),thrown:true)
    }
    mutating func advance(_ dt:CGFloat,course:WindowCourse,rails:[Rail])->Rail? {
        guard dt>0 else {return nil}
        let k=course.scale
        let start=position
        let gravity=1850*k
        position.x += velocity.dx*dt
        position.y += (velocity.dy-0.5*gravity*dt)*dt
        velocity.dy -= gravity*dt
        velocity.dx *= exp(-dt*0.68)
        let left=course.floor.lo,right=course.floor.hi
        if position.x<left && velocity.dx<0 {
            position.x=left;velocity.dx *= -0.53
        } else if position.x>right && velocity.dx>0 {
            position.x=right;velocity.dx *= -0.53
        }
        let top=course.gate.y-course.height-7*k
        if position.y>top && velocity.dy>0 {
            position.y=top;velocity.dy *= -0.20
        }
        guard velocity.dy<=0 else {return nil}
        var hit:Rail?
        var contactX=position.x
        let drop=max(0.000001,start.y-position.y)
        for rail in rails where !rail.wall && rail.edge != .floor {
            guard rail.base<=start.y+0.001,rail.base>=position.y,
                  hit == nil || rail.base>hit!.base else {continue}
            let x=start.x+(position.x-start.x)*min(1,max(0,(start.y-rail.base)/drop))
            if x>=rail.lo && x<=rail.hi {hit=rail;contactX=x}
        }
        if hit==nil && position.y<=course.floor.base {hit=course.floor}
        guard let rail=hit else {return nil}
        position=rail.point(contactX)
        // A single short rebound on a hard landing. Let her settle on the
        // second contact even if the underlying window has moved again.
        if !bounced && -velocity.dy>555*k && rail.base<top-25*k {
            bounced=true
            velocity.dy=min(259*k,-velocity.dy*0.225)
            velocity.dx *= 0.45
            return nil
        }
        velocity = .zero
        return rail
    }
}
