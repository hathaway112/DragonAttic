import AppKit

var checks=0
func check(_ ok:Bool,_ message:@autoclosure ()->String) {
    if !ok {print("FAIL",message());exit(4)}
    checks+=1
}

let desktop=WindowCourse(visible:CGRect(x:0,y:32,width:960,height:535),
                         anchor:Anchor(middle:480,edge:568,width:179,band:32,scale:2))
let high=PlayWindow(id:9,box:CGRect(x:170,y:135,width:620,height:190))
let low=PlayWindow(id:10,box:CGRect(x:30,y:64,width:900,height:100))
let centre=CGPoint(x:480,y:340)
typealias Trip=RooftopTrip
func reach(_ trip:Trip,_ phase:Trip.Phase,at pointer:CGPoint?=nil,rate:Int=60,limit:Double=6) {
    for _ in 0..<Int(Double(rate)*limit) where !trip.done && trip.phase != phase {
        trip.tick(1/Double(rate),pointer:pointer)
    }
    check(trip.phase == phase,"expected \(phase), got \(trip.phase) at \(trip.age) (\(rate) Hz)")
}
func home(_ trip:Trip,rate:Int=60) {
    reach(trip,.finished,rate:rate,limit:30)
    check(trip.pose.foot==trip.course.gate && trip.pose.cursor==nil,"clean return")
}
func sprint(physics:Bool=true,meet:Bool=false)->Trip {
    let trip=Trip(course:desktop,windows:[high],physics:physics,canMeetCursor:meet)
    reach(trip,.sprint)
    check(trip.rail?.edge == .top,"start on top rail")
    return trip
}
func grip(at point:CGPoint=centre,rate:Int=60,automatic:Bool=false)->Trip {
    let trip=Trip(course:desktop,windows:[low],hunt:true,automatic:automatic)
    reach(trip,.cling,at:point,rate:rate)
    for _ in 0..<Int(0.26*Double(rate)) {trip.tick(1/Double(rate),pointer:point)}
    check(trip.pose.cursor==point && trip.pose.cue == .caught,"recognizable catch")
    return trip
}
let moving=sprint()
var frame=high
var lean:CGFloat=0
for _ in 1...12 {
    frame.box=frame.box.offsetBy(dx:4,dy:1)
    moving.refresh([frame])
    moving.tick(1.0/30,pressed:true)
    lean=max(lean,abs(moving.pose.lean))
    check(moving.phase == .sprint && abs(moving.pose.foot.y-frame.box.maxY)<1.5,"follow a slowly dragged support")
}
for _ in 0..<26 {moving.tick(1.0/60)}
check(lean>0.02 && abs(moving.pose.lean)<0.004 && abs(moving.pose.foot.y-frame.box.maxY)<0.02,"spring settles without sliding")
for _ in 0..<4 where moving.phase == .sprint {
    frame.box=frame.box.offsetBy(dx:47,dy:0)
    moving.refresh([frame])
    moving.tick(1.0/30,pressed:true)
}
check(moving.phase == .scramble && moving.pose.contact==0,"multi-sample sharp pull")
moving.refresh([low])
var stride:CGFloat=0
for _ in 0..<40 where moving.phase == .scramble {
    stride=max(stride,moving.pose.stride)
    moving.tick(1.0/120)
}
check(stride>7.5 && moving.phase == .lookDown,"finish both steps before glancing down")
moving.tick(0.21)
check(moving.pose.cue == .surprise && moving.phase == .lookDown,"look-down cue")
reach(moving,.fall)
var bounces=0,previous:CGFloat = -1
for _ in 0..<180 where moving.phase == .fall {
    moving.tick(1.0/60)
    let impact=moving.pose.impact
    if previous<0 && impact>=0 && moving.phase == .fall {bounces+=1}
    previous=impact
}
check(moving.phase == .recover && moving.rail?.id==low.id && bounces==1,"catch lower window and rebound once, got \(String(describing:moving.rail)), bounces \(bounces)")
home(moving)
let resize=sprint()
var wider=high;wider.box.size.width+=65
resize.refresh([wider])
check(resize.phase == .sprint,"resize is not a flick")
let obscurer=PlayWindow(id:50,box:CGRect(x:20,y:90,width:916,height:370))
resize.refresh([obscurer,wider])
check(resize.phase == .scramble,"hidden rail")
resize.recall();home(resize)
let plain=sprint(physics:false)
plain.refresh([])
check(plain.phase == .flight && plain.pose.lean==0,"classic rerouting available")
home(plain)
let downward=sprint()
var pulled=high;pulled.box=pulled.box.offsetBy(dx:0,dy:-91)
downward.refresh([pulled])
check(downward.phase == .scramble,"vertical pull")
downward.refresh([])
reach(downward,.recover)
check(downward.rail?.edge == .floor,"empty desktop fallback")
home(downward)
print("PASS move, settle, pull, glance, bounce, occlusion, classic mode")

// Check the same motion in points per second at all supported refresh rates.
for rate in [30,60,80,120] {
    let dt=1/Double(rate)
    let game=grip(rate:rate)
    for i in 1...rate {
        let tip=CGPoint(x:480+CGFloat(i)*130/CGFloat(rate),y:340+12*sin(CGFloat(i)*0.13))
        game.tick(dt,pointer:tip)
        let foot=game.pose.foot,angle=game.pose.angle
        let dx=foot.x-sin(angle)*32-tip.x-4,dy=foot.y+cos(angle)*32-tip.y+7
        check(game.phase == .cling && hypot(dx,dy)<0.02,"moving hand anchor at \(rate) Hz")
    }
    check(game.pose.cue == .shake && game.pose.angle < -0.03,"prompt and trailing swing")
    for i in 1...rate/2 {
        game.tick(dt,pointer:CGPoint(x:610+(i%2==0 ? -6:6),y:340))
    }
    check(game.phase == .cling,"jitter cannot throw")
    let count=max(2,rate/12)
    for i in 1...count {
        game.tick(dt,pointer:CGPoint(x:610+90*CGFloat(i)/CGFloat(count),y:340))
    }
    check(game.phase == .cling,"single fast stroke cannot throw")
    for i in 1...count where game.phase == .cling {
        game.tick(dt,pointer:CGPoint(x:700-90*CGFloat(i)/CGFloat(count),y:340))
    }
    check(game.phase == .thrown && game.pose.cursor==nil,"reverse flick at \(rate) Hz")
    let x=game.pose.foot.x
    game.tick(dt,pointer:centre)
    check(game.pose.foot.x<x,"throw follows last direction")
    reach(game,.recover,rate:rate)
    game.tick(0.2)
    check(game.pose.cue == .sulk,"reaction upon landing")
    home(game,rate:rate)
    let escaped=grip(rate:rate)
    escaped.tick(dt,pointer:centre,pressed:true)
    check(escaped.phase == .fall && escaped.pose.cursor==nil,"press to release")
    home(escaped)
    let missed=Trip(course:desktop,windows:[],hunt:true)
    home(missed,rate:rate)
}
for point in [CGPoint(x:1,y:552),CGPoint(x:958,y:552),CGPoint(x:2,y:35),CGPoint(x:958,y:35)] {
    let edge=grip(at:point)
    check(edge.pose.foot.y>=desktop.floor.base && edge.pose.foot.x>=desktop.floor.lo &&
          edge.pose.foot.x<=desktop.floor.hi && edge.pose.foot.y+78<=desktop.gate.y,"edge bounds")
    edge.tick(1.0/60,pointer:CGPoint(x:-1200,y:200))
    // At the bottom of the display the landing may happen on this very tick.
    let atFloor=edge.phase == .recover && edge.rail?.edge == .floor
    check((edge.phase == .fall || atFloor) && edge.pose.cursor==nil,"release on another screen at \(point), got \(edge.phase)")
    home(edge)
}
let idle=grip(automatic:true)
reach(idle,.fall,at:centre,limit:6)
check(idle.age<8,"passive hold is limited")
home(idle)
let interrupted=Trip(course:desktop,windows:[],hunt:true,automatic:true)
interrupted.tick(0.24,pointer:centre)
interrupted.tick(1.0/60,pointer:centre,pressed:true)
check(interrupted.returning,"a click interrupts an unsolicited descent")
home(interrupted)
let parked=sprint(meet:true)
let stationary=CGPoint(x:parked.pose.foot.x,y:parked.pose.foot.y+35)
for _ in 0..<30 {parked.tick(1.0/60,pointer:stationary)}
check(!parked.chased,"normal route ignores a stationary pointer")
parked.recall();home(parked)
let manual=grip()
reach(manual,.fall,at:centre,limit:10)
check(manual.age>9 && manual.age<11,"manual timeout")
home(manual)
for meet in [false,true] {
    let nearby=sprint(meet:meet)
    for _ in 0..<14 {
        let f=nearby.pose.foot
        nearby.tick(1.0/60,pointer:CGPoint(x:f.x,y:f.y+35))
    }
    check(nearby.chased==meet,"pointer encounter respects preference")
    nearby.recall();home(nearby)
}
var invite=CursorInvitation()
let shifted=CGPoint(x:centre.x+24,y:centre.y)
check(!invite.ready(centre,at:359,eligible:true),"initial cooldown")
check(!invite.ready(centre,at:360,eligible:true) && !invite.ready(centre,at:800,eligible:true),"unattended desktop")
check(!invite.ready(shifted,at:801,eligible:true) && !invite.ready(shifted,at:802,eligible:true),"no interruption mid-move")
check(invite.ready(shifted,at:802.3,eligible:true),"recent motion followed by pause")
check(!invite.ready(shifted,at:802.4,eligible:false) && !invite.ready(shifted,at:804,eligible:true),"disabled or holding a button disarms")
invite.postpone(805,delay:400)
check(!invite.ready(centre,at:1200,eligible:true),"subsequent cooldown")
print("PASS hand anchor, gesture, timeout, edges, click-through release, cooldown")
print("Play checks:",checks)

// Irregular display ticks, negative screen origins, slow frames, moving
// targets, all flick directions, and recalls at different phases.
var randomState:UInt64=20270102
func vary(_ a:CGFloat,_ b:CGFloat)->CGFloat {
    randomState=randomState &* 2862933555777941757 &+ 3037000493
    return a+(b-a)*CGFloat(randomState>>32)/CGFloat(UInt32.max)
}
var throwsSeen=0,frames=0
let runs=240
for i in 0..<runs {
    let w:CGFloat=[480,735,960,1280,1470,1728,2560,3456][i%8],h=w*0.625
    let x:CGFloat=i%3==0 ? -w:i%3==1 ? 0:1440,y:CGFloat=i%5==0 ? -h:0
    let screen=WindowCourse(visible:CGRect(x:x,y:y+30,width:w,height:h-62),
                            anchor:Anchor(middle:x+w/2,edge:y+h-32,width:179,band:i%2==0 ? 32:0,scale:i%3==1 ? 1:2))
    let k=screen.scale
    var plates=[PlayWindow]()
    for j in 0..<(i%5) {
        let r=CGRect(x:x+vary(-0.1,0.78)*w,y:y+vary(0.08,0.52)*h,width:w*vary(0.3,0.76),height:h*vary(0.16,0.43))
        plates.append(PlayWindow(id:CGWindowID(j+1),box:r))
    }
    let game=Trip(course:screen,windows:plates,seed:i,hunt:true,automatic:i%4==1)
    let aim=CGPoint(x:x+w*vary(0.33,0.67),y:y+h*vary(0.40,0.69))
    let theta=vary(-.pi,.pi),fps:CGFloat=[30,60,80,90,120][i%5]
    let skip=i%7==0
    var old=screen.gate,thrown=false
    while !game.done && game.age<28 {
        let dt=vary(0.86,1.12)/fps
        let elapsed=max(0,game.time-0.55)
        let motion:CGFloat=elapsed<0.095 ? elapsed/0.095 : max(-0.4,1-(elapsed-0.095)/0.095)
        let distance:CGFloat=game.phase == .cling ? motion*105*k:0
        let tip=CGPoint(x:aim.x+distance*cos(theta),y:aim.y+distance*sin(theta))
        if skip && game.age>CGFloat(i%42)/10 {game.recall()}
        if frames%7==0 && !plates.isEmpty {
            plates[0].box=plates[0].box.offsetBy(dx:vary(-20,20),dy:vary(-12,12))
            game.refresh(plates)
        }
        game.tick(dt,pointer:tip)
        let pose=game.pose,p=pose.foot
        let sizes=[7,8,8,4,5,8,6,6,6,8,8]
        check(sizes.indices.contains(pose.row) && (0..<sizes[pose.row]).contains(pose.cell),"atlas access on run \(i)")
        check(pose.angle.isFinite && pose.lean.isFinite && p.x>=screen.field.minX && p.x<=screen.field.maxX &&
              p.y>=screen.field.minY-0.01 && p.y<=screen.gate.y+0.01,"out of bounds at \(p), \(game.phase) on run \(i)")
        check(hypot(old.x-p.x,old.y-p.y)<max(3800*dt,0.012*w),"unexpected step \(old) to \(p), \(game.phase) at \(game.time) on run \(i)")
        old=p;frames+=1
        if game.phase == .thrown {thrown=true}
    }
    if thrown {throwsSeen+=1}
    check(game.done && game.pose.foot==screen.gate && (skip || thrown),"unfinished cursor trip \(i), thrown \(thrown)")
}
print("PASS varied displays and throws",runs,"trips",throwsSeen,"throws",frames,"frames")
print("All play assertions:",checks)
