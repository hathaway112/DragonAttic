import AppKit
import AVFoundation

let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let base=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let studio=base.appendingPathComponent("build/previews")
let painter=AtticArt(resources:base.appendingPathComponent("assets"))
let home=Home(prefs:nil,store:nil)
let background=Desk.backdrop(painter)
let W=Desk.w,H=Desk.h,anchor=Desk.anchor
let route=RooftopTrip(course:Desk.course,windows:Desk.panes)
let click=0.96,leaving=1.34
let exitMotion=IslandMotion(from:anchor.pose(.room),to:anchor.pose(.tiny),start:click,animated:true)
var entry:IslandMotion?
let fps=World.fps,total=fps*16
let args=CommandLine.arguments.dropFirst()
let suffix=args.first ?? "take1"
let movie=studio.appendingPathComponent(suffix+".mp4")
func cursor(_ c:CGContext,_ t:Double){
    guard t<1.83 else {return}
    let a=World.curve(t,0.03,0.62),b=World.curve(t,1,1.8)
    c.saveGState()
    c.setAlpha(1-World.curve(t,1.1,1.63))
    c.translateBy(x:558-114*a+122*b,y:382+154*a-148*b)
    if t>=click && t<click+0.27 {
        let p=(t-click)/0.27
        c.setStrokeColor(World.rgb(0xfff7c9,1-p));c.setLineWidth(1.6)
        c.strokeEllipse(in:World.circle(0,0,5+20*p))
    }
    let q:[CGPoint]=[.zero,CGPoint(x:0,y:-16),CGPoint(x:4,y:-12),CGPoint(x:7,y:-18.4),CGPoint(x:10,y:-17.1),CGPoint(x:7,y:-10.6),CGPoint(x:13.1,y:-10.4)]
    c.setShadow(offset:CGSize(width:0,height:-1),blur:2,color:World.rgb(0x090628,0.48))
    c.addLines(between:q);c.closePath()
    c.setFillColor(World.rgb(0x0d0c12));c.setStrokeColor(World.rgb(0xffffff));c.setLineWidth(1.2);c.setLineJoin(.round)
    c.drawPath(using:.fillStroke)
    c.restoreGState()
}
func step(_ index:Int) {
    let t=Double(index)/Double(fps)
    home.clock=t
    if t>=leaving {route.tick(1/Double(fps))}
    if route.done && entry==nil {
        entry=IslandMotion(from:anchor.pose(.tiny),to:anchor.pose(.tucked),start:t,animated:true)
        print("Docked at",t,"after",route.visited.map{($0.id,$0.edge.rawValue)})
    }
    home.hovered=t>0.46 && t<click ? .parkour:nil
    home.shape=t<click ? .room:route.done ? .tucked:.tiny
    home.outing=t<click || route.done ? .inside:t<leaving ? .departing:route.returning ? .returning:.running
    home.reading=HouseReading(battery:86,charging:false,night:false,music:route.done,player:route.done ? "Apple Music":nil,bpm:nil)
}
func paint(_ c:CGContext,_ index:Int) {
    let t=Double(index)/Double(fps)
    let pose=(entry ?? exitMotion).value(at:t)
    c.draw(background,in:World.rect(0,0,W,H))
    let f=anchor.bounds(pose).integral
    c.saveGState()
    c.translateBy(x:f.minX,y:f.minY)
    c.saveGState()
    if pose.small<0.999 {c.setShadow(offset:CGSize(width:0,height:-4),blur:pose.room>0 ? 18:10,color:World.rgb(0x0d091a,0.30*(1-pose.small)))}
    c.addPath(anchor.outline(pose,in:f));c.setFillColor(World.rgb(0));c.fillPath()
    c.restoreGState()
    painter.render(home,in:c,anchor:anchor,frame:f,pose:pose)
    c.restoreGState()
    if home.away && t>=leaving {painter.drawRunner(route,in:c)}
    cursor(c,t)
}
func save(_ image:CGImage,_ name:String) {
    let bitmap=NSBitmapImageRep(cgImage:image)
    try! bitmap.representation(using:.png,properties:[:])!.write(to:studio.appendingPathComponent(name+".png"))
}
let tests=[0.62,1.20,2.09,2.77,3.25,3.70,4.36,5.42,6.21,7.23,7.81,8.78,9.96,10.7,11.6,12.72,13.08,13.50,14.03,15.4]
let frames=tests.map{Int(($0*Double(fps)).rounded())}
func sheet(_ image:(Int)->CGImage)->CGImage {
    let paper=CGContext(data:nil,width:1536,height:1200,bitsPerComponent:8,bytesPerRow:0,space:World.space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (i,index) in frames.enumerated(){
        let sample=image(index)
        if [3,6,7,9].contains(i){save(sample,"\(suffix)-\(i)")}
        paper.draw(sample,in:CGRect(x:i%4*384,y:960-i/4*240,width:384,height:240))
    }
    return paper.makeImage()!
}
if args.contains("--test") {
    var next=0
    let contact=sheet{index in
        while next<=index {step(next);next+=1}
        return World.image(Int(W*2),Int(H*2)){paint($0,index)}
    }
    save(contact,suffix+"-sheet")
} else {
    try Movie.make(movie,width:Int(W*2),height:Int(H*2),count:total){c,i in step(i);paint(c,i)}
    let asset=AVURLAsset(url:movie)
    let gen=AVAssetImageGenerator(asset:asset)
    gen.requestedTimeToleranceBefore = .zero;gen.requestedTimeToleranceAfter = .zero
    try await Movie.validate(asset,size:CGSize(width:W*2,height:H*2),duration:16)
    precondition(route.done && Set(route.visited.map(\.id)).count==3)
    let contact=sheet{index in try! gen.copyCGImage(at:CMTime(value:Int64(index),timescale:Int32(fps)),actualTime:nil)}
    save(contact,suffix+"-sheet")
    print("Verified 1920 × 1200 / 60 FPS / 16 seconds / silent")
}
