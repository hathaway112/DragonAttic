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
}

final class RooftopTrip {
    enum Phase:String {case descend, flight, land, sprint, rest, push, home, ascend, finished}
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

    init(course:WindowCourse,windows:[PlayWindow],seed:Int=0) {
        self.course=course;self.seed=seed
        choices=course.rails(windows)
        pose=RunnerPose(foot:course.gate)
        start=course.hang;goal=course.hang
        let count=Set(choices.filter{$0.id != 0}.map(\.id)).count
        stops=count==0 ? 3:min(6,max(4,count+1))
    }
    private func begin(_ next:Phase,_ seconds:CGFloat) {
        phase=next;time=0;duration=seconds
    }
    // Only the current support follows a moved window. Large displacements,
    // occlusions or a close cause a new jump from the actual position.
    func refresh(_ windows:[PlayWindow]) {
        choices=course.rails(windows)
        guard let current=rail,!returning else {return}
        let at=phase == .flight ? goal:pose.foot
        let candidates=choices.filter{$0.sameSide(as:current)}
        if let next=candidates.min(by:{$0.gap(at)<$1.gap(at)}) {
            let u=unit((current.coordinate(at)-current.lo)/max(current.length,1))
            let new=next.point(next.lo+next.length*u)
            if length(new,at)<140*course.scale {
                follow=next
                return
            }
        }
        replans+=1
        if replans>=6 {recall()} else {launch()}
    }
    private func updateRail(_ dt:CGFloat) {
        guard var current=rail,let next=follow,current != next else {return}
        let t=1-exp(-26*dt)
        func move(_ a:CGFloat,_ b:CGFloat)->CGFloat {abs(a-b)<0.25 ? b:blend(a,b,t)}
        current.lo=move(current.lo,next.lo)
        current.hi=move(current.hi,next.hi)
        current.base=move(current.base,next.base)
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
        start=pose.foot;initialAngle=pose.angle;goal=point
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
            jump(to:course.hang,returning:true)
        }
    }
    private func nextPhase() {
        switch phase {
        case .descend:launch()
        case .flight:
            if let rail {visited.append(rail)}
            begin(.land,0.14)
        case .land:begin(.sprint,max(0.43,distance/(course.scale*(rail?.wall == true ? 302:253))))
        case .sprint:
            let pause=rail?.wall==true ? 0.04:(visited.count==2 || visited.count==stops ? 0.69:0.16)
            begin(.rest,pause)
        case .rest:begin(.push,0.135)
        case .push:
            if visited.count>=stops || age>18 {recall()} else {launch()}
        case .home:begin(.ascend,1.33)
        case .ascend:begin(.finished,1)
        case .finished:break
        }
    }
    func tick(_ seconds:Double) {
        guard seconds.isFinite,seconds>=0 else {return}
        var remaining=CGFloat(min(0.25,seconds))
        repeat {
            if done {return}
            let dt=min(1.0/60,remaining)
            age+=dt;time+=dt;remaining-=dt
            if age>22 && !returning {recall()}
            updateRail(dt)
            renderPose()
            if time+0.00001>=duration {
                let over=max(0,time-duration)
                nextPhase()
                time=over
                renderPose()
            }
            if (pose.air>0.07 || pose.running) && age-lastTrail>=0.015 {
                let x=pose.foot.x-sin(pose.angle)*17*course.scale
                let y=pose.foot.y+cos(pose.angle)*17*course.scale
                trail.append((age,CGPoint(x:x,y:y)));lastTrail=age
            }
            trail.removeAll{age-$0.time>0.13}
        } while remaining>0.000001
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
        case .land,.sprint,.rest,.push:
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
                if phase == .land {u=u0}
            }
            let foot=r.point(r.lo+u*r.length)
            pose=RunnerPose(foot:foot,angle:r.angle,row:0,cell:0,contact:1)
            switch phase {
            case .land:
                pose.row=4;pose.cell=4;pose.impact=time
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
