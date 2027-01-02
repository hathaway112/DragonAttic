import AppKit
import QuartzCore
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let screen=NSScreen.screens.first!
let s=screen.visibleFrame
let course=WindowCourse(visible:s,anchor:Anchor(screen))
var fixtures=[CGWindowID:NSPanel]()
func snapshot()->[PlayWindow] {
    CATransaction.flush()
    RunLoop.current.run(until:Date(timeIntervalSinceNow:0.06))
    let rows=PlayWindow.read(primaryTop:screen.frame.maxY,excluding:-1)
    return rows.filter{fixtures[$0.id] != nil}
}
func check(_ value:Bool,_ text:String) {
    print(value ? "PASS":"FAIL",text)
    if !value {exit(7)}
}
for rect in [CGRect(x:38,y:225,width:380,height:333),CGRect(x:480,y:124,width:400,height:286),CGRect(x:951,y:260,width:397,height:390)] {
    let f=CGRect(x:s.minX+rect.minX*s.width/1470,y:s.minY+rect.minY*s.height/858,width:rect.width*s.width/1470,height:rect.height*s.height/858).integral
    let win=NSPanel(contentRect:f,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    win.isOpaque=false;win.backgroundColor = .clear;win.hasShadow=false;win.level = .normal
    win.isReleasedWhenClosed=false;win.hidesOnDeactivate=false;win.ignoresMouseEvents=true
    win.animationBehavior = .none;win.orderFrontRegardless()
    fixtures[CGWindowID(win.windowNumber)]=win
}
let layout=snapshot()
print("AppKit panels",layout.map{$0.box})
check(layout.count==3 && layout.allSatisfy{$0.box==fixtures[$0.id]?.frame},"all three actual WindowServer coordinates")
check(!PlayWindow.read(primaryTop:screen.frame.maxY).contains(where:{fixtures[$0.id] != nil}),"self-exclusion in production scanner")
let run=RooftopTrip(course:course,windows:layout)
for _ in 0...1800 where !run.done {run.tick(1.0/60)}
check(run.done && Set(run.visited.map(\.id)).count==3,"three different real window supports before return")
let yank=RooftopTrip(course:course,windows:layout)
while yank.phase != .sprint && !yank.done {yank.tick(1.0/60)}
let window=fixtures[yank.rail!.id]!
let homeRect=window.frame
let direction:CGFloat=homeRect.midX<s.midX ? 1:-1
let origin=yank.pose.foot
window.setFrame(homeRect.offsetBy(dx:direction*157,dy:0),display:true)
yank.refresh(snapshot())
check(yank.phase == .scramble && yank.pose.foot==origin,"real rapid window pull breaks contact without teleporting")
window.setFrame(homeRect,display:true)
yank.recall()
for _ in 0..<205 where !yank.done {yank.tick(1.0/60)}
check(yank.done && snapshot()==layout,"recall mid-scramble and restore the fixtures")
let dynamic=RooftopTrip(course:course,windows:layout)
while dynamic.phase != .sprint && !dynamic.done {dynamic.tick(1.0/60)}
let selected=dynamic.rail!.id
let first=fixtures[selected]!
let old=first.frame
first.setFrame(old.offsetBy(dx:12,dy:49),display:true)
let moved=snapshot()
dynamic.refresh(moved)
var peakLean:CGFloat=0
for _ in 0..<18 {dynamic.tick(1.0/60);peakLean=max(peakLean,abs(dynamic.pose.lean))}
print("support from",old.maxY,"to",first.frame.maxY,"soles",dynamic.pose.foot.y)
check(abs(dynamic.pose.foot.y-first.frame.maxY)<0.1,"feet follow moved window")
check(peakLean>0.003 && abs(dynamic.pose.lean)<peakLean,"real window displacement produces a damped lean")
let before=dynamic.pose.foot
first.orderOut(nil)
let shrunk=snapshot()
dynamic.refresh(shrunk)
check(shrunk.count==2 && dynamic.rail?.id != selected && before==dynamic.pose.foot && dynamic.replans==1,"removed window triggers a continuous reroute")
check(dynamic.phase == .scramble,"disappearing support leaves dragon treading air")
for _ in 0..<32 {dynamic.tick(1.0/60)}
check(dynamic.phase == .lookDown && dynamic.pose.cue == .surprise,"looks down before falling")
for _ in 0..<14 {dynamic.tick(1.0/60)}
check(dynamic.phase == .fall && dynamic.pose.foot.y<before.y,"free fall after looking down")
for w in fixtures.values {w.orderOut(nil);w.close()}
let cleared=snapshot()
dynamic.refresh(cleared)
for _ in 0...1800 where !dynamic.done {dynamic.tick(1.0/60)}
check(dynamic.done && dynamic.visited.last?.edge == .floor && cleared.isEmpty,"empty desktop fallback and test windows released")
