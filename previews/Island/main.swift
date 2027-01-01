import AppKit
import AVFoundation

let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let painter=AtticArt(resources:URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("assets"))
let home=Home(prefs:nil,store:nil)
let backdrop=World.background()
let W=World.W,H=World.H
let anchor=Anchor(middle:W/2,edge:H-32,width:179,band:32,scale:2)
var pose=anchor.pose(.tucked)
var motion:IslandMotion?
var previousIndex = -1
let testFile=NSWorkspace.shared.icon(forFile:World.note.path)
let strip=ShelfStrip(shelf:home.shelf,frame:AtticArt.shelfRect)
var stripSnapshot:CGImage?
var stripFrame=AtticArt.shelfRect

func prepareShelf(){
    strip.refresh()
    strip.layoutSubtreeIfNeeded()
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(strip.bounds.width*2),pixelsHigh:Int(strip.bounds.height*2),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:32)!
    rep.size=strip.bounds.size
    strip.cacheDisplay(in:strip.bounds,to:rep)
    stripSnapshot=rep.cgImage
}
func arrow(_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ frame:CGFloat) {
    c.saveGState()
    c.translateBy(x:x,y:y)
    let seq=[61,89,111,141,179,226,318]
    for f in seq {
        let p=(frame-CGFloat(f))/9
        if p>=0 && p<1 {
            c.setStrokeColor(World.rgb(0xfffbf5,1-p))
            c.setLineWidth(1.8)
            c.strokeEllipse(in:World.circle(0,0,6+p*18))
        }
    }
    let pts:[CGPoint]=[.zero,CGPoint(x:0,y:-16),CGPoint(x:4,y:-12),CGPoint(x:7,y:-18.4),CGPoint(x:10,y:-17.1),CGPoint(x:7,y:-10.6),CGPoint(x:13.1,y:-10.4)]
    c.setShadow(offset:CGSize(width:0,height:-1),blur:2,color:World.rgb(0x100c32,0.58))
    c.addLines(between:pts); c.closePath()
    c.setFillColor(World.rgb(0x0f0d14)); c.setStrokeColor(World.rgb(0xffffff)); c.setLineWidth(1.25); c.setLineJoin(.round)
    c.drawPath(using:.fillStroke)
    c.restoreGState()
}
func mouse(_ t:CGFloat)->CGPoint {
    let keys:[(CGFloat,CGFloat,CGFloat)] = [
        (0,564,228),(7,544,258),(24,439,433),(34,449,434),(43,455,435),(59,713,319),(63,713,319),
        (80,403,437),(90,445,438),(100,478,400),(111,480,405),(123,440,381),(140,411,304),
        (144,414,303),(156,472,253),(164,482,250),(178,320,163),(184,320,162),(200,474,205),
        (214,488,215),(225,210,161),(235,242,170),(252,260,220),(282,252,230),(302,398,254),
        (317,550,209),(323,551,210),(345,650,198),(359,670,188)
    ]
    for (a,b) in zip(keys,keys.dropFirst()) where t>=a.0 && t<=b.0 {
        let p=World.curve(t,a.0,b.0)
        return CGPoint(x:a.1*(1-p)+b.1*p,y:a.2*(1-p)+b.2*p+sin(p * .pi)*min(8,0.12*abs(a.2-b.2)))
    }
    return .zero
}
func render(_ c:CGContext,_ index:Int) {
    let t=Double(index)/Double(World.fps)
    let phase=CGFloat(t)*24
    let i=Int(phase.rounded(.down))
    let cursor=mouse(phase)
    home.clock=9+t
    let playing=i<73 || (179..<244).contains(i)
    home.reading=HouseReading(battery:i>=254 ? 20:21,charging:i>=300,night:false,music:playing,player:i<73 ? "Apple Music":"网易云音乐",bpm:nil)
    let state:Shape
    if i<27 || (53..<78).contains(i) {state = .tucked}
    else if i<111 {state = .peek}
    else {state = .room}
    if let m=motion {pose=m.value(at:home.clock)}
    if home.shape != state {
        motion=IslandMotion(from:pose,to:anchor.pose(state),start:home.clock,animated:true)
        home.shape=state
    }
    home.dragging = (78..<89).contains(i)
    switch i != previousIndex ? i:-1 {
    case 89:home.receive([World.note]);prepareShelf()
    case 111:home.greeting()
    case 141:home.pet()
    case 179:home.audioTab=true;home.announce(.greeting,"这首歌，本龙也想听。",2.25)
    case 226:home.audioTab=false
    case 254:home.announce(.charger,"只剩 20% 啦，快接上电源。",6)
    case 300:home.until=home.clock
    case 318:home.lamp()
    default:break
    }
    previousIndex=i
    c.draw(backdrop,in:World.rect(0,0,W,H))
    World.symbol(c,i>=300 ? "battery.100.bolt":"battery.25",560,H-16,13)
    World.type("周四 22:46",707,H-16,13,.medium)
    let frame=anchor.bounds(pose).integral
    c.saveGState()
    c.translateBy(x:frame.minX,y:frame.minY)
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-5),blur:pose.room>0 ? 22:12,color:World.rgb(0x100c20,0.34))
    c.addPath(anchor.outline(pose,in:frame))
    c.setFillColor(World.rgb(0));c.fillPath()
    c.restoreGState()
    if pose.room==1 {
        let pt=CGPoint(x:cursor.x-frame.minX,y:cursor.y-frame.minY)
        home.hovered=painter.hit(pt)?.action
    }
    painter.render(home,in:c,anchor:anchor,frame:frame,pose:pose)
    if pose.room==1 && !home.audioTab,let img=stripSnapshot {c.draw(img,in:stripFrame)}
    c.restoreGState()
    if (64..<89).contains(i) {
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-1),blur:2,color:World.rgb(0x050323,0.38))
        testFile.draw(in:World.rect(cursor.x+9,cursor.y-36,36,36),from:.zero,operation:.sourceOver,fraction:0.85)
        if i>=78 {
            c.setFillColor(World.rgb(0x29c360));c.fillEllipse(in:World.circle(cursor.x+13,cursor.y-18,7))
            World.type("+",cursor.x+13,cursor.y-18,13,.bold)
        }
        c.restoreGState()
    }
    arrow(c,cursor.x,cursor.y,phase)
}

do{
    let suffix=CommandLine.arguments.dropFirst().first ?? "preview"
    let url=World.files.appendingPathComponent(suffix+".mp4")
    try Movie.make(url,draw:render)
    try await Movie.inspect(url)
} catch {print(error);exit(1)}
