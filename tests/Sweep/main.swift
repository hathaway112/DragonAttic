import CoreGraphics
import Foundation
var state:UInt64=7427
func rnd(_ a:CGFloat,_ b:CGFloat)->CGFloat {
    state=state &* 2862933555777941757 &+ 3037000493
    return a+(b-a)*CGFloat(state>>32)/CGFloat(UInt32.max)
}
var total=0, xOutside=0, yOutside=0, trackMiss=0, unfinished=0,airGaps=0
var peak:CGFloat=0,maxStep:CGFloat=0
for i in 0..<600 {
    let width=[CGFloat(812),1280,1440,1470,1920,2560,3200][i%7]
    let h=width*0.625
    let left=(i%4==0 ? -1:0)*Int(width)
    let bottom=i%6==0 ? -h:0
    let anchor=Anchor(middle:CGFloat(left)+width/2,edge:bottom+h-32,width:179,band:i%3==0 ? 32:0,scale:i%2==0 ? 2:1)
    let field=WindowCourse(visible:CGRect(x:CGFloat(left),y:bottom+45,width:width,height:h-77),anchor:anchor)
    var windows=[PlayWindow]()
    for id in 0..<(i%8) {
        let win=PlayWindow(id:CGWindowID(id+1),box:CGRect(x:CGFloat(left)+rnd(-width*0.2,width-39),y:bottom+rnd(-0.2*h,h*0.77),width:rnd(112,width*0.95),height:rnd(63,h*0.95)))
        windows.append(win)
    }
    let trip=RooftopTrip(course:field,windows:windows,seed:i)
    var pos=trip.pose.foot
    var n=0
    while !trip.done && trip.age<30 {
        let dt=1.0/CGFloat([30,60,120][i%3])
        if n%41==0 && n>0 && !windows.isEmpty && i%4==0 {
            let k=n%windows.count
            windows[k].box=windows[k].box.offsetBy(dx:rnd(-105,105),dy:rnd(-88,88))
            trip.refresh(windows)
        }
        if n==i%500 && i%6==0 {trip.recall()}
        trip.tick(dt)
        let pt=trip.pose.foot
        let delta=hypot(pt.x-pos.x,pt.y-pos.y)
        maxStep=max(maxStep,delta/dt)
        if pt.x<field.field.minX-1 || pt.x>field.field.maxX+1 {xOutside+=1}
        if pt.y<field.field.minY-1 || pt.y>field.field.maxY+1 {yOutside+=1}
        if trip.phase == .sprint, let r=trip.rail, r.gap(pt)>0.01 {trackMiss+=1}
        if delta>max(6,width*0.1) {airGaps+=1}
        n+=1;total+=1;pos=pt
    }
    if !trip.done {unfinished+=1}
    peak=max(peak,trip.age)
}
print("frames",total,"field misses",xOutside,yOutside,"track misses",trackMiss,"unreturned",unfinished,"jumps",airGaps,"time max",peak,"max speed",maxStep)
if xOutside+yOutside+trackMiss+unfinished+airGaps>0 {exit(1)}
