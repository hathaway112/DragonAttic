import AppKit

private func unit(_ x:CGFloat)->CGFloat {min(1,max(0,x))}
private func ease(_ x:CGFloat)->CGFloat {let t=unit(x);return t*t*(3-2*t)}
private func blend(_ x:CGFloat,_ y:CGFloat,_ p:CGFloat)->CGFloat {x+(y-x)*p}
private func length(_ a:CGPoint,_ b:CGPoint)->CGFloat {hypot(b.x-a.x,b.y-a.y)}
private func mix(_ a:CGPoint,_ b:CGPoint,_ t:CGFloat)->CGPoint {
    CGPoint(x:blend(a.x,b.x,t),y:blend(a.y,b.y,t))
}

struct RunnerPose {
    // Shoes are the common origin for the atlas, all landings and wall rotations.
    var foot:CGPoint
    var angle:CGFloat=0
    var row=4,cell=1
    var grip:CGFloat=0
    var contact:CGFloat=0
    var impact:CGFloat = -1
    var air:CGFloat=0
    var running=false
    var stride:CGFloat=0
    var lean:CGFloat=0
    var cursor:CGPoint?
    var cue:Cue?
    enum Cue:String {case surprise, caught, shake, sulk}
    static func gripPoint(_ tip:CGPoint,scale k:CGFloat)->CGPoint {
        // Keep the pointer below her face, just inside the arrow head.
        CGPoint(x:tip.x+4*k,y:tip.y-7*k)
    }
}

final class RooftopTrip {
    enum Phase:String {
        case descend, flight, land, sprint, rest, push, home, ascend, finished
        case scramble, lookDown, fall, pounce, cling, thrown, recover
    }
    let course:WindowCourse
    let seed:Int
    private(set) var phase=Phase.descend
    private(set) var pose:RunnerPose
    private(set) var rail:Rail?
    private(set) var age:CGFloat=0
    private(set) var time:CGFloat=0
    private(set) var duration:CGFloat=1.62
    private(set) var visited=[Rail]()
    private(set) var trail=[(time:CGFloat,point:CGPoint)]()
    private(set) var replans=0
    var returning:Bool {phase == .home || phase == .ascend || phase == .finished}
    var done:Bool {phase == .finished}
    private var choices:[Rail]
    private var follow:Rail?
    private var start:CGPoint,goal:CGPoint
    private var initialAngle:CGFloat=0
    private var u0:CGFloat=0, u1:CGFloat=1
    private var distance:CGFloat=0
    private var direction:CGFloat=1
    private var lastTrail:CGFloat = -1
    private let stops:Int
    private var windows:[PlayWindow]
    private var support=SupportMotion()
    private var sway=Sway()
    private var flight:FreeFlight?
    private var reboundAt:CGFloat = -1
    private var shake=ShakeGesture()
    private var lastPointer:CGPoint?
    private var pointer:CGPoint?
    private var pointerSpeed=CGVector.zero
    private var nearTime:CGFloat=0
    private var lastApproach:CGFloat = -1
    private(set) var chased=false
    private var tossed=false
    private var deadline:CGFloat=22
    private let automatic:Bool
    let hunt:Bool
    var physicsEnabled:Bool
    var canMeetCursor:Bool
    var usingCursor:Bool {phase == .pounce || phase == .cling}
    private var grounded:Bool {
        phase == .land || phase == .sprint || phase == .rest || phase == .push || phase == .recover
    }

    init(course:WindowCourse,windows:[PlayWindow],seed:Int=0,physics:Bool=true,
         hunt:Bool=false,automatic:Bool=false,canMeetCursor:Bool=true) {
        self.course=course;self.seed=seed
        self.windows=windows;self.hunt=hunt;self.automatic=automatic
        self.physicsEnabled=physics;self.canMeetCursor=canMeetCursor
        if hunt {duration=0.74}
        choices=course.rails(windows)
        pose=RunnerPose(foot:course.gate)
        start=course.hang;goal=course.hang
        let count=Set(choices.filter{$0.id != 0}.map(\.id)).count
        stops=count==0 ? 3:min(6,max(4,count+1))
    }
    private func begin(_ next:Phase,_ seconds:CGFloat) {
        phase=next;time=0;duration=seconds
    }
    // A lost foothold starts a delayed fall. A lost destination while in
    // flight still redirects the jump. Neither event teleports the sprite.
    func refresh(_ windows:[PlayWindow]) {
        let before=self.windows
        self.windows=windows
        choices=course.rails(windows)
        guard let current=rail,!returning else {return}
        if current.edge == .floor && grounded {return}
        let old=before.first{$0.id==current.id}?.box
        let box=windows.first{$0.id==current.id}?.box
        let pulled=grounded && physicsEnabled && support.pulled(from:old,to:box,at:age,scale:course.scale)
        let at=phase == .flight ? goal:pose.foot
        let candidates=choices.filter{$0.sameSide(as:current)}
        if !pulled,let next=candidates.min(by:{$0.gap(at)<$1.gap(at)}) {
            let u=unit((current.coordinate(at)-current.lo)/max(current.length,1))
            let new=next.point(next.lo+next.length*u)
            let covered=old==box && next.gap(at)>40*course.scale && !current.wall
            if !covered && length(new,at)<140*course.scale {
                follow=next
                return
            }
        }
        replans+=1
        if replans>=6 {recall()}
        else if grounded && physicsEnabled {loseSupport()}
        else {launch()}
    }
    private func updateRail(_ dt:CGFloat) {
        guard var current=rail,let next=follow else {return}
        if grounded && physicsEnabled {
            let offset=((next.lo-current.lo)+(next.hi-current.hi))*0.5
            let tangent=current.edge == .left ? -offset:offset
            sway.step(dt,toward:min(0.30,max(-0.30,tangent/(112*course.scale))),hanging:false)
        }
        guard current != next else {return}
        let t=1-exp(-26*dt)
        // Follow the surface normal more tightly than the direction of travel.
        // The feet stay on the sill while the body still has room to sway.
        let normal=grounded && physicsEnabled ? 1-exp(-68*dt):t
        func move(_ a:CGFloat,_ b:CGFloat,_ factor:CGFloat)->CGFloat {abs(a-b)<0.25 ? b:blend(a,b,factor)}
        current.lo=move(current.lo,next.lo,t)
        current.hi=move(current.hi,next.hi,t)
        current.base=move(current.base,next.base,normal)
        rail=current
        goal=current.point(current.lo+current.length*u0)
    }
    private func bestRail() -> Rail {
        let current=rail ?? visited.last
        let roots=Set(choices.filter{$0.id != 0}.map(\.id))
        let unique=roots.count>1
        let first=visited.isEmpty && rail==nil
        let pos=pose.foot
        func rating(_ r:Rail,_ index:Int)->CGFloat {
            let previous=visited.filter{$0.sameSide(as:r)}.count
            var score:CGFloat
            switch r.edge {
            case .top:score=620
            case .bottom:score=first && !unique ? 50:330
            case .floor:score=10
            case .left,.right:score=first && !unique ? 305:145
            }
            if let current {
                if r.sameSide(as:current) {score-=1250}
                if r.id==current.id && unique {score-=920}
                if r.wall && current.wall {score-=260}
            }
            if unique && !visited.contains(where:{$0.id==r.id}) {score+=570}
            if first && r.wall && ((seed%2==0) == (r.edge == .left)) {score+=65}
            score += min(380,r.length)*0.25-min(1900,r.gap(pos))*0.27
            score -= CGFloat(previous)*180
            score += CGFloat((index*29+seed*17+visited.count*47)%83)
            return score
        }
        return choices.enumerated().max {rating($0.element,$0.offset)<rating($1.element,$1.offset)}?.element ?? course.floor
    }
    private func launch() {
        let r=bestRail(),k=course.scale
        rail=r;follow=r
        let pos=r.coordinate(pose.foot)
        let gap=max(0.01,r.length)
        let local=unit((pos-r.lo)/gap)
        let sign:CGFloat
        if r.wall {
            sign=local>0.52 ? -1:1
        } else if abs(local-0.5)<0.08 {
            sign=(seed+visited.count)%2==0 ? 1:-1
        } else {sign=local<0.5 ? 1:-1}
        let variable=CGFloat((seed*31+visited.count*53)%122)
        let reach=min(gap,(r.wall ? 285+variable*0.55:342+variable)*k)
        let run=reach/gap
        let inset=min(0.035,max(0,(1-run)*0.5))
        if sign>0 {
            u0=max(inset,min(1-run-inset,local+min(0.22,113*k/gap)))
            u1=min(1,u0+run)
        } else {
            u0=min(1-inset,max(run+inset,local-min(0.22,113*k/gap)))
            u1=max(0,u0-run)
        }
        direction=sign
        distance=abs(u1-u0)*gap
        jump(to:r.point(r.lo+u0*gap),returning:false)
    }
    private func jump(to point:CGPoint,returning:Bool) {
        start=pose.foot;initialAngle=pose.angle+pose.lean;goal=point
        sway.reset()
        let dx=abs(goal.x-start.x),dy=abs(goal.y-start.y),k=course.scale
        let lateral=0.36+dx/(1010*k)
        let vertical=0.28+sqrt(2*dy/(1530*k))
        let seconds=max(0.48,min(1.65,max(lateral,vertical)))
        begin(returning ? .home:.flight,seconds)
    }
    func recall() {
        if returning {return}
        if phase == .descend {
            let played=unit(time/duration)
            begin(.ascend,1.33)
            time=(1-played)*duration
        } else {
            rail=nil;follow=nil
            flight=nil;pointer=nil;lastPointer=nil;shake=ShakeGesture()
            jump(to:course.hang,returning:true)
        }
    }
    private func resetSupport() {
        let box=windows.first{$0.id==rail?.id}?.box
        support.reset(to:box,at:age)
        sway.reset()
    }
    private func loseSupport() {
        start=pose.foot
        initialAngle=pose.angle+pose.lean
        if let r=rail,r.wall {direction=r.edge == .left ? 1:-1}
        rail=nil;follow=nil
        sway.reset()
        nearTime=0
        begin(.scramble,0.32)
    }
    private func drop(stroke:CGVector?=nil) {
        let k=course.scale
        initialAngle=pose.angle+pose.lean
        rail=nil;follow=nil
        reboundAt = -1
        shake=ShakeGesture()
        if let stroke {
            tossed=true
            flight=FreeFlight.toss(pose.foot,stroke:stroke,scale:k)
            begin(.thrown,3.6)
        } else {
            let vx=phase == .lookDown ? direction*78*k : min(300*k,max(-300*k,pointerSpeed.dx*0.22))
            flight=FreeFlight(position:pose.foot,velocity:CGVector(dx:vx,dy:-20*k))
            begin(.fall,3.6)
        }
    }
    private func landOn(_ r:Rail, at pos:CGPoint) {
        rail=r;follow=r
        flight=nil
        resetSupport()
        let u=unit((pos.x-r.lo)/max(1,r.length))
        u0=u
        direction=u0<0.5 ? 1:-1
        u1=unit(u+direction*min(0.65,250*course.scale/r.length))
        distance=abs(u1-u0)*r.length
        goal=r.point(r.lo+u*r.length)
        visited.append(r)
        begin(.recover,tossed ? 1.24:0.55)
    }
    private func advanceFall(_ dt:CGFloat) {
        guard var body=flight else {return}
        let bounced=body.bounced
        let hit=body.advance(dt,course:course,rails:choices)
        if !bounced && body.bounced {reboundAt=age}
        if let hit {landOn(hit,at:body.position)}
        else {flight=body}
    }
    private func limitedFoot(_ p:CGPoint)->CGPoint {
        let f=course.floor
        return CGPoint(x:min(f.hi,max(f.lo,p.x)),
                       y:min(course.gate.y-course.height-7*course.scale,max(f.base,p.y)))
    }
    // The arrow's hot spot remains untouched. Place the two drawn gloves
    // around its head and let the feet swing below this moving joint.
    private func hangingFoot(_ tip:CGPoint,angle:CGFloat)->CGPoint {
        let k=course.scale
        let grip=RunnerPose.gripPoint(tip,scale:k)
        return limitedFoot(CGPoint(x:grip.x+32*k*sin(angle),y:grip.y-32*k*cos(angle)))
    }
    private func pounce() {
        chased=true
        start=pose.foot;initialAngle=pose.angle+pose.lean
        rail=nil;follow=nil
        sway.reset()
        goal=pointer.map{hangingFoot($0,angle:0)} ?? start
        deadline=max(deadline,age+12)
        let seconds=min(1.05,0.32+length(start,goal)/(1310*course.scale))
        begin(.pounce,seconds)
    }
    private func approach(_ dt:CGFloat) {
        guard let point=pointer else {return}
        let destination=hangingFoot(point,angle:0)
        let gap=length(goal,destination)
        if gap>0 {goal=mix(goal,destination,min(1,dt*1570*course.scale/gap))}
    }
    private func tryCatch() {
        if let point=pointer,length(pose.foot,hangingFoot(point,angle:0))<12*course.scale {
            sway.reset()
            shake=ShakeGesture()
            begin(.cling,automatic ? 5.8:9)
        } else if time>=2.1 || automatic && pointer==nil {
            if hunt {recall()} else {drop()}
        }
    }
    private func moveWithPointer(_ dt:CGFloat) {
        guard let pointer else {drop();return}
        let k=course.scale
        let idle=0.034*sin(time*3.9)*(1-unit(abs(pointerSpeed.dx)/(85*k)))
        let lean=min(0.60,max(-0.60,idle-pointerSpeed.dx/(1320*k)))
        sway.step(dt,toward:lean,hanging:true)
        let end=hangingFoot(pointer,angle:sway.angle)
        let gap=length(pose.foot,end)
        let foot=gap<0.001 ? end:mix(pose.foot,end,min(1,dt*3100*k/gap))
        if gap>160*k {drop();return}
        pose.foot=foot
    }

    private func samplePointer(_ point:CGPoint?,pressed:Bool,dt:CGFloat)->CGVector? {
        defer {lastPointer=pointer}
        let k=course.scale
        pointer=point.flatMap { p in
            p.x.isFinite && p.y.isFinite && course.field.insetBy(dx:-3,dy:-1).contains(p) && !pressed ? p:nil
        }
        guard let tip=pointer else {
            pointerSpeed = .zero
            nearTime=0;lastApproach = -1
            return nil
        }
        if let last=lastPointer,dt>0 {
            let f=1-exp(-28*dt)
            pointerSpeed.dx=blend(pointerSpeed.dx,(tip.x-last.x)/dt,f)
            pointerSpeed.dy=blend(pointerSpeed.dy,(tip.y-last.y)/dt,f)
            if hypot(pointerSpeed.dx,pointerSpeed.dy)>45*k {lastApproach=age}
        }
        if phase == .cling && time>=0.16 {
            return shake.observe(tip,at:age+dt,scale:k)
        }
        if !hunt && !chased && canMeetCursor && age<18 &&
           (phase == .sprint || phase == .rest || phase == .lookDown || phase == .fall) {
            let middle=CGPoint(x:pose.foot.x-35*k*sin(pose.angle),y:pose.foot.y+35*k*cos(pose.angle))
            nearTime=length(tip,middle)<=91*k ? nearTime+dt:0
            // A runner passing a parked cursor is not an invitation.
            if nearTime>=0.17 && age-lastApproach<0.28 {flight=nil;pounce()}
        } else {nearTime=0}
        return nil
    }
    private func nextPhase() {
        switch phase {
        case .descend:if hunt {pounce()} else {launch()}
        case .flight:
            if let rail {visited.append(rail)}
            resetSupport()
            begin(.land,0.14)
        case .land:begin(.sprint,max(0.43,distance/(course.scale*(rail?.wall == true ? 302:253))))
        case .sprint:
            let pause=rail?.wall==true ? 0.04:(visited.count==2 || visited.count==stops ? 0.69:0.16)
            begin(.rest,pause)
        case .rest:begin(.push,0.135)
        case .push:
            if visited.count>=stops || age>18 {recall()} else {launch()}
        case .scramble:
            start=pose.foot
            begin(.lookDown,0.39)
        case .lookDown:drop()
        case .pounce:tryCatch()
        case .cling:drop()
        case .thrown,.fall:recall()
        case .recover:
            if hunt || visited.count>=stops || age>18 {recall()}
            else {tossed=false;begin(.sprint,max(0.43,distance/(course.scale*244)))}
        case .home:begin(.ascend,1.33)
        case .ascend:begin(.finished,1)
        case .finished:break
        }
    }
    func tick(_ seconds:Double,pointer tip:CGPoint?=nil,pressed:Bool=false) {
        guard seconds.isFinite,seconds>=0,!done else {return}
        var remaining=CGFloat(min(0.25,seconds))
        let last=lastPointer
        let stroke=samplePointer(tip,pressed:pressed,dt:remaining)
        let destination=pointer
        let frame=remaining
        if (phase == .pounce && pressed) ||
            (automatic && hunt && phase == .descend && pointer==nil) {recall()}
        repeat {
            if done {return}
            let dt=min(1.0/120,remaining)
            age+=dt;time+=dt;remaining-=dt
            if let last,let destination,frame>0 {
                pointer=mix(last,destination,1-remaining/frame)
            }
            if age>deadline && !returning {recall()}
            updateRail(dt)
            switch phase {
            case .pounce:approach(dt)
            case .cling:moveWithPointer(dt)
            case .fall,.thrown:advanceFall(dt)
            default:break
            }
            renderPose()
            if time+0.00001>=duration {
                let over=max(0,time-duration)
                let prior=phase
                nextPhase()
                if phase != prior && prior != .pounce {time=over}
                renderPose()
            }
            if (pose.air>0.07 || pose.running) && age-lastTrail>=0.015 {
                let x=pose.foot.x-sin(pose.angle)*17*course.scale
                let y=pose.foot.y+cos(pose.angle)*17*course.scale
                trail.append((age,CGPoint(x:x,y:y)));lastTrail=age
            }
            trail.removeAll{age-$0.time>0.13}
        } while remaining>0.000001
        if let stroke,phase == .cling {drop(stroke:stroke);renderPose()}
    }
    private func renderPose() {
        let p=unit(time/duration),k=course.scale
        switch phase {
        case .descend,.ascend:
            let f=phase == .descend ? p:1-p
            // Three pulls on the star cords, with brief holds. The same contact
            // poses play in reverse if the player calls her back mid-descent.
            let down=0.29*ease((f-0.02)/0.21)+0.32*ease((f-0.28)/0.22)+0.39*ease((f-0.56)/0.26)
            let sway=sin(f*5.4*CGFloat.pi)*sin(f * .pi)
            let foot=CGPoint(x:course.gate.x+5*k*sway,y:blend(course.gate.y,course.hang.y,down))
            pose=RunnerPose(foot:foot,angle:0.085*sway,row:4,cell:(f>0.3 && f<0.58) ? 3:1,grip:ease(f/0.1))
        case .flight,.home:
            let back=phase == .home
            let endAngle=back ? 0:rail?.angle ?? 0
            let lead=0.72*p+0.28*ease(p)
            var foot=mix(start,goal,lead)
            // Solve the vertical parabola through both contacts and its apex.
            // A flight from a high ledge peaks earlier than a jump to one.
            let high=max(start.y,goal.y)
            let lift=min(148*k,52*k+abs(goal.x-start.x)*0.125)
            let apex=max(high,min(high+lift,course.gate.y-course.height-9*k))
            let curve=pow(sqrt(max(0,apex-start.y))+sqrt(max(0,apex-goal.y)),2)
            foot.y=blend(start.y,goal.y,p)+curve*p*(1-p)
            let progress=sin(.pi*p)
            let lean=(goal.x<start.x ? 1.0 : -1.0)*progress*0.155
            var angle=initialAngle*(1-ease(p/0.32))+endAngle*ease((p-0.59)/0.41)+lean
            // Push away from a wall before a second contact on the same side.
            if abs(initialAngle)>1 && abs(endAngle)>1 && initialAngle*endAngle>0 {
                foot.x-=sin(endAngle)*progress*88*k
            }
            if back {
                foot.x+=min(62,abs(goal.x-start.x)*0.11)*progress*(goal.x>start.x ? 1:-1)
                angle*=1-ease((p-0.74)/0.26)
            }
            let cell=back ? (p>0.78 ? 1:2) : p<0.22 ? 1:p<0.68 ? 2:3
            let grip=back ? ease((p-0.93)/0.07):(visited.isEmpty && replans==0 ? 1-ease(p/0.10):0)
            pose=RunnerPose(foot:foot,angle:angle,row:4,cell:cell,grip:grip,
                            contact:back || visited.isEmpty ? 0:max(0,1-p*6),air:progress)
        case .pounce:
            let progress=ease(p)
            var foot=mix(start,goal,progress)
            let space=max(0,course.gate.y-course.height-6*k-max(start.y,goal.y))
            foot.y+=min(space,93*k)*4*progress*(1-progress)
            let sign:CGFloat=goal.x<start.x ? 1:-1
            let tilt=initialAngle*(1-ease(p*3))+sign*0.25*sin(p * .pi)
            let cell=p<0.52 ? 1:3
            pose=RunnerPose(foot:foot,angle:tilt,row:4,cell:cell,
                            grip:hunt ? 1-ease(p/0.12):0,air:sin(p * .pi))
        case .cling:
            let arm=time<0.32 ? 0:time<0.72 ? 1:time.truncatingRemainder(dividingBy:2)<0.25 ? 2:0
            pose=RunnerPose(foot:pose.foot,angle:sway.angle,row:time<0.72 ? 5:6,cell:arm)
            pose.cursor=pointer
            if time<0.84 {pose.cue = .caught}
            else if time<3.2 {pose.cue = .shake}
        case .scramble:
            let target=limitedFoot(CGPoint(x:start.x+direction*39*k,y:start.y))
            var foot=mix(start,target,1-pow(1-p,2))
            foot.y+=sin(p * .pi)*4*k
            let stride=8*p
            pose=RunnerPose(foot:foot,angle:initialAngle*(1-ease(p))+direction*0.13*sin(p * .pi),
                            row:direction>0 ? 1:2,cell:(Int(stride)+1)%8,running:true,stride:stride)
        case .lookDown:
            let progress=Int(min(3,p*5))
            let foot=CGPoint(x:start.x,y:start.y-2*k*ease(p))
            pose=RunnerPose(foot:limitedFoot(foot),angle:direction * -0.12*ease(p),
                            row:direction>0 ? 9:10,cell:direction>0 ? 4+progress:3-progress)
            if p>0.28 {pose.cue = .surprise}
        case .fall,.thrown:
            guard let body=flight else {return}
            let vx=body.velocity.dx/(970*k)
            let vy=body.velocity.dy/(990*k)
            let tilt=blend(initialAngle,min(0.57,max(-0.57,-vx*0.48+sin(time*16)*0.10)),ease(time/0.15))
            let impact=reboundAt>=0 && age-reboundAt<0.31 ? age-reboundAt:-1
            pose=RunnerPose(foot:body.position,angle:tilt,row:5,cell:0,impact:impact,
                            air:min(1,0.46+abs(vy)*0.45))
            if body.thrown && !body.bounced {
                pose.row=4;pose.cell=vy>0.08 ? 1:3
            } else if body.bounced {pose.row=4;pose.cell=4}
            if time<0.23 && !body.bounced {pose.cue = .surprise}
        case .land,.sprint,.rest,.push,.recover:
            guard let r=rail else {return}
            var u=u1
            let motion:CGFloat
            // A short acceleration and braking zone surround constant-speed
            // strides. Animation frames are indexed by distance, not by timer.
            if phase == .sprint {
                let ramp:CGFloat=0.13
                if p<ramp {motion=p*p/(2*ramp*(1-ramp))}
                else if p>1-ramp {motion=1-pow(1-p,2)/(2*ramp*(1-ramp))}
                else {motion=(p-ramp*0.5)/(1-ramp)}
                u=blend(u0,u1,motion)
            } else {
                motion=0
                if phase == .land || phase == .recover {u=u0}
            }
            let foot=r.point(r.lo+u*r.length)
            pose=RunnerPose(foot:foot,angle:r.angle,row:0,cell:0,contact:1)
            if physicsEnabled {pose.lean=sway.angle}
            switch phase {
            case .land:
                pose.row=4;pose.cell=4;pose.impact=time
            case .recover:
                if time<0.31 {pose.impact=time}
                if time<0.15 {pose.row=4;pose.cell=4}
                else if tossed {
                    pose.row=5;pose.cell=time<0.37 ? 4:time<0.63 ? 5:time<0.90 ? 6:2
                    pose.cue = .sulk
                } else {pose.row=8;pose.cell=time<0.34 ? 2:3}
            case .sprint:
                pose.running=true
                pose.row=(r.wall ? direction * (r.edge == .left ? -1:1):direction)>0 ? 1:2
                pose.stride=distance*motion/(15.4*k)
                pose.cell=(Int(pose.stride.rounded())+1)%8
                if time<0.17 {pose.impact=0.14+time}
            case .rest:
                if r.wall {pose.row=4;pose.cell=0}
                else if duration>0.35 {
                    let wave=[0,1,2,1,2,3,0]
                    pose.row=3;pose.cell=wave[min(wave.count-1,Int(p*CGFloat(wave.count)))]
                } else {pose.row=direction>0 ? 9:10;pose.cell=3}
            case .push:pose.row=4;pose.cell=0
            default:break
            }
        case .finished:pose=RunnerPose(foot:course.gate)
        }
    }
}
