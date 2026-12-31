import AppKit

let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let paint=AtticArt(resources:root.appendingPathComponent("assets"))
let h=Home(prefs:nil,store:nil)
h.reading=HouseReading(battery:90,charging:false,night:false,music:true,player:"Apple Music",bpm:nil)
let W:CGFloat=372,H:CGFloat=144
let anchor=Anchor(middle:W/2,edge:H-32,width:179,band:32,scale:2)
func view(_ c:CGContext,_ pose:IslandPose,_ showStatus:Bool) {
    c.saveGState()
    c.clip(to:CGRect(x:0,y:0,width:W,height:H))
    let sky=World.colorfade([World.rgb(0x3a4c78), World.rgb(0x606ba0), World.rgb(0xb68f9c),World.rgb(0xd5ab97)])
    c.drawLinearGradient(sky,start:CGPoint(x:0,y:H),end:CGPoint(x:W+12,y:6),options:[.drawsAfterEndLocation,.drawsBeforeStartLocation])
    World.shine(c,74,15,164,0xc7d9ff,0.38)
    World.shine(c,W-30,-40,220,0xffcf9a,0.72)
    c.setFillColor(World.rgb(0xffffff,0.06))
    c.fill(World.rect(0,H-32,W,32))
    c.setFillColor(World.rgb(0x2e2731,0.1))
    c.fill(World.rect(0,H-32,W,0.5))
    if showStatus {
        World.type("帮助",29,H-16,13,.semibold,0.97)
        World.symbol(c,"wifi",W-32,H-16,13)
    }
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:0),blur:9,color:World.rgb(0x0c0e28,0.20))
    c.setFillColor(World.rgb(0xf9f9fc,0.97))
    c.fill(World.rect(0,0,W,H-43))
    c.restoreGState()
    let frame=anchor.bounds(pose).integral
    c.translateBy(x:frame.minX,y:frame.minY)
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-4),blur:12,color:World.rgb(0x150e2a,0.23))
    c.addPath(anchor.outline(pose,in:frame));c.setFillColor(World.rgb(0x000000));c.fillPath()
    c.restoreGState()
    paint.render(h,in:c,anchor:anchor,frame:frame,pose:pose)
    c.restoreGState()
}
let compare=World.image(Int(W*4),Int(H*2)){c in
    h.shape = .tucked;h.clock=33
    view(c,anchor.pose(.tucked),true)
    c.translateBy(x:W,y:0)
    h.shape = .peek;h.clock+=0.291
    view(c,anchor.pose(.peek),true)
    c.setFillColor(World.rgb(0x1c1e31,0.16))
    c.fill(World.rect(-0.5,0,1,H))
}
func save(_ img:CGImage,_ url:URL) {
    let rep=NSBitmapImageRep(cgImage:img)
    try! rep.representation(using:.png,properties:[:])!.write(to:url)
}
save(compare,root.appendingPathComponent("build/previews/白龙小屋-刘海对照.png"))
let sequence=World.image(Int(W*4),Int(H*10)){c in
    for (row,target) in [Shape.peek,.tucked].enumerated() {
        let m=IslandMotion(from:anchor.pose(row==0 ? .tucked : .peek),to:anchor.pose(target),start:0,animated:true)
        for i in 0..<10 {
            c.saveGState()
            h.shape=target;h.clock=32+Double(i)*m.duration/9
            c.translateBy(x:CGFloat(i%2)*W,y:CGFloat(4-i/2)*H)
            let p=m.value(at:h.clock-32)
            if row==0 {view(c,p,false)}
            c.restoreGState()
        }
    }
}
save(sequence,root.appendingPathComponent("build/previews/opening.png"))
