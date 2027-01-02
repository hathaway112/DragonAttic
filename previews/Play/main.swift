import AppKit
import AVFoundation

// This is a synthetic desktop. Only window bounds, timestamps and pointer
// samples are choreographed. Both trips use the shipping physics and renderer.
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let painter=AtticArt(resources:URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("assets"))
painter.prepareRunner()
let home=Home(prefs:nil,store:nil)
let anchor=Desk.anchor,arena=Desk.course
let still=[PlayWindow(id:3,box:CGRect(x:80,y:78,width:311,height:209)),
           PlayWindow(id:2,box:CGRect(x:654,y:77,width:264,height:166))]
let wallpaper=Desk.backdrop(painter,panes:still)
let original=CGRect(x:236,y:168,width:396,height:237)
let front=World.image(Int(original.width+64)*2,Int(original.height+64)*2){ c in
    Desk.draw(PlayWindow(id:1,box:CGRect(origin:CGPoint(x:32,y:32),size:original.size)),art:painter,in:c)
}
let fps=World.fps,seconds=19
let tag=CommandLine.arguments.dropFirst().first ?? "Play"
let preview=CommandLine.arguments.contains("--test")
let movie=World.files.appendingPathComponent(tag+".mp4")
let startRun=0.92,startGame=9.32
var box=original
var pointer=CGPoint.zero
var trip:RooftopTrip?
var motion=IslandMotion(from:anchor.pose(.room),to:anchor.pose(.tiny),start:startRun,animated:true)
var hasRun=false,hasPlayed=false
var log=[RooftopTrip.Phase]()
var returned=0
func position(_ t:Double)->CGRect {
    let drag=World.curve(t,3.59,4.06)
    let back=World.curve(t,4.06,4.49)
    let flick=World.curve(t,4.49,4.67)
    return original.offsetBy(dx:73*drag-63*back+281*flick,dy:29*drag-14*back-9*flick)
}
func path(_ t:Double)->CGPoint {
    let grab=CGPoint(x:original.midX,y:original.maxY-19)
    let free=CGPoint(x:position(5).midX,y:position(5).maxY-19)
    let notch=CGPoint(x:480,y:564)
    func glide(_ a:CGPoint,_ b:CGPoint,_ begin:Double,_ end:Double,_ lift:CGFloat=0)->CGPoint {
        let p=World.curve(t,begin,end)
        return CGPoint(x:a.x+(b.x-a.x)*p,y:a.y+(b.y-a.y)*p+4*lift*p*(1-p))
    }
    if t<startRun {return glide(CGPoint(x:516,y:441),CGPoint(x:399,y:538),0.08,0.62,18)}
    if t<3.59 {return glide(CGPoint(x:399,y:538),grab,1.1,2.46,-10)}
    if t<4.68 {return CGPoint(x:box.midX,y:box.maxY-19)}
    if t<startGame {return glide(free,notch,5.76,6.42,32)}
    let a=CGPoint(x:573,y:328),b=CGPoint(x:333,y:380),d=CGPoint(x:487,y:427)
    if t<11.27 {return glide(notch,a,startGame+0.06,10.21,-22)}
    if t<12.59 {return glide(a,b,11.27,12.59,49)}
    if t<13.97 {return glide(b,d,12.59,13.97,-87)}
    let end=CGPoint(x:363,y:418)
    if t<14.32 {return glide(d,end,14.21,14.32)}
    if t<14.46 {return glide(end,CGPoint(x:557,y:431),14.32,14.46)}
    return glide(CGPoint(x:557,y:431),CGPoint(x:404,y:246),14.77,15.86,-20)
}
func step(_ index:Int) {
    let t=Double(index)/Double(fps)
    box=position(t)
    pointer=path(t)
    let windows=[PlayWindow(id:1,box:box)]+still
    home.clock=t;home.hovered=t>0.46 && t<startRun ? .parkour:nil
    home.reading=HouseReading(battery:86,charging:false,night:false,music:false,player:nil,bpm:nil)
    if !hasRun && t>=startRun {hasRun=true;home.outing = .departing;home.shape = .tiny}
    if !hasPlayed && t>=startGame {
        precondition(returned==1)
        hasPlayed=true
        home.outing = .departing;home.shape = .tiny
        motion=IslandMotion(from:anchor.pose(.tucked),to:anchor.pose(.tiny),start:t,animated:true)
    }
    if home.outing == .departing && motion.progress(at:t)>=1 {
        home.outing = .running
        trip=RooftopTrip(course:arena,windows:windows,hunt:hasPlayed)
    }
    guard let game=trip else {return}
    if index%2==0 {game.refresh(windows)}
    if !hasPlayed && t>=6.56 {game.recall()}
    game.tick(1/Double(fps),pointer:pointer,pressed:t>=3.48 && t<4.82)
    if log.last != game.phase {
        log.append(game.phase)
        print(String(format:"%5.2f",t),game.phase.rawValue,game.pose.foot,"rail",game.rail?.id ?? 0)
    }
    if game.returning {home.outing = .returning}
    if game.done {
        returned+=1
        motion=IslandMotion(from:anchor.pose(.tiny),to:anchor.pose(.tucked),start:t,animated:true)
        home.outing = .inside;home.shape = .tucked
        trip=nil
    }
}
func arrow(_ c:CGContext,at t:Double) {
    c.saveGState()
    defer {c.restoreGState()}
    c.translateBy(x:pointer.x,y:pointer.y)
    for tap in [startRun,3.48,6.56,startGame] where t>=tap && t-tap<0.35 {
        let p=(t-tap)/0.35
        c.setStrokeColor(World.rgb(0xffd483,1-p));c.setLineWidth(2)
        c.strokeEllipse(in:World.circle(0,0,4+23*p))
    }
    if t>=3.48 && t<4.82 {
        c.setFillColor(World.rgb(0x8d5add,0.18));c.fillEllipse(in:World.circle(0,0,16))
        c.setStrokeColor(World.rgb(0x8357cd,0.61));c.setLineWidth(1.2)
        c.strokeEllipse(in:World.circle(0,0,16))
    }
    let q:[CGPoint]=[.zero,CGPoint(x:0,y:-16),CGPoint(x:4,y:-12),CGPoint(x:7,y:-18.4),
                     CGPoint(x:10,y:-17.1),CGPoint(x:7,y:-10.6),CGPoint(x:13.1,y:-10.4)]
    c.setShadow(offset:CGSize(width:0,height:-1),blur:2,color:World.rgb(0x090628,0.55))
    c.addLines(between:q);c.closePath()
    c.setFillColor(World.rgb(0x0d0c12));c.setStrokeColor(World.rgb(0xffffff))
    c.setLineWidth(1.2);c.setLineJoin(.round);c.drawPath(using:.fillStroke)
}
let labels:[(Double,Double,String,String)]=[
    (0,2.7,"figure.run","点「去跑酷」，等她跳上窗沿"),
    (2.7,4.3,"arrow.left.and.right","慢慢拖动窗口"),
    (4.3,5.85,"wind","趁她站稳，突然把窗口抽走"),
    (5.85,8.14,"house.fill","点一下刘海，叫她回家"),
    (8.4,10.95,"shift.fill","按住 ⇧ 点刘海，再把鼠标移到桌面"),
    (10.95,13.36,"cursorarrow.motionlines","抓到啦，带她兜个圈"),
    (13.36,15.27,"arrow.left.and.right","快速左右晃动鼠标"),
    (15.55,18.85,"heart.fill","轻轻点一下鼠标，她也会松手")]
func hints(_ c:CGContext,at t:Double) {
    guard let (a,b,icon,title)=labels.first(where:{t>=$0.0 && t<$0.1}) else {return}
    let alpha=World.curve(t,a,a+0.12)*(1-World.curve(t,b-0.12,b))
    c.saveGState()
    defer {c.restoreGState()}
    c.setAlpha(alpha)
    let width=ceil((title as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:15,weight:.semibold)]).width)+74
    let r=CGRect(x:480-width/2,y:18-5*(1-alpha),width:width,height:39)
    let path=CGPath(roundedRect:r,cornerWidth:19.5,cornerHeight:19.5,transform:nil)
    c.setFillColor(World.rgb(0x171126,0.91));c.addPath(path);c.fillPath()
    c.setLineWidth(0.7);c.setStrokeColor(World.rgb(0xf1d7ff,0.35));c.addPath(path);c.strokePath()
    painter.symbol(icon,r.minX+24,r.midY,15,ink(0xffdf9f))
    World.type(title,r.midX+13,r.midY,15,.semibold)
}
func paint(_ c:CGContext,_ index:Int) {
    let t=Double(index)/Double(fps)
    c.draw(wallpaper,in:World.rect(0,0,Desk.w,Desk.h))
    c.draw(front,in:box.insetBy(dx:-32,dy:-32))
    let pose=motion.value(at:t),frame=anchor.bounds(pose).integral
    c.saveGState()
    c.translateBy(x:frame.minX,y:frame.minY)
    c.saveGState()
    if pose.small<0.999 {c.setShadow(offset:CGSize(width:0,height:-4),blur:pose.room>0 ? 18:10,color:World.rgb(0x0d091a,0.30*(1-pose.small)))}
    c.addPath(anchor.outline(pose,in:frame));c.setFillColor(World.rgb(0));c.fillPath()
    c.restoreGState()
    painter.render(home,in:c,anchor:anchor,frame:frame,pose:pose)
    c.restoreGState()
    if let trip {painter.drawRunner(trip,in:c)}
    arrow(c,at:t)
    hints(c,at:t)
}
let samples=[0.74,1.84,3.32,4.02,4.77,5.14,5.6,6.14,7.24,9.06,10.10,11.14,12.42,13.61,14.27,14.55,14.94,15.73,16.87,18.82]
let slots=samples.map{Int(($0*Double(fps)).rounded())}
let board=CGContext(data:nil,width:1664,height:1300,bitsPerComponent:8,bytesPerRow:0,space:World.space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
func sample(_ frame:CGImage,_ slot:Int) {
    board.draw(frame,in:CGRect(x:slot%4*416,y:1040-slot/4*260,width:416,height:260))
    if [3,5,11,13,17].contains(slot) {World.writePNG(frame,tag+"-\(slot).png")}
}
if preview {
    for i in 0..<seconds*fps {
        step(i)
        if let j=slots.firstIndex(of:i) {sample(World.image(1920,1200){paint($0,i)},j)}
    }
} else {
    try Movie.make(movie,width:1920,height:1200,count:seconds*fps) {c,i in step(i);paint(c,i)}
    let asset=AVURLAsset(url:movie)
    try await Movie.validate(asset,size:CGSize(width:1920,height:1200),duration:Double(seconds))
    let gen=AVAssetImageGenerator(asset:asset)
    gen.requestedTimeToleranceBefore = .zero;gen.requestedTimeToleranceAfter = .zero
    for (j,i) in slots.enumerated() {
        let frame=try gen.copyCGImage(at:CMTime(value:Int64(i),timescale:Int32(fps)),actualTime:nil)
        sample(frame,j)
    }
}
World.writePNG(board.makeImage()!,tag+"-sheet.png")
precondition(returned==2 && [.scramble,.lookDown,.fall,.pounce,.cling,.thrown,.recover].allSatisfy{log.contains($0)})
print("PASS both games, return and release")
