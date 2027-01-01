import AppKit
import UniformTypeIdentifiers

enum Desk {
    static let w:CGFloat=960,h:CGFloat=600
    static let anchor=Anchor(middle:480,edge:568,width:179,band:32,scale:2)
    static let course=WindowCourse(visible:CGRect(x:0,y:32,width:w,height:h-65),anchor:anchor)
    static let panes=[PlayWindow(id:1,box:CGRect(x:28,y:104,width:307,height:197)),
                      PlayWindow(id:2,box:CGRect(x:350,y:58,width:264,height:166)),
                      PlayWindow(id:3,box:CGRect(x:639,y:142,width:288,height:209))]
    static func text(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ bold:NSFont.Weight = .regular,_ centered:Bool=false) {
        let a:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:bold),.foregroundColor:color]
        let d=(s as NSString).size(withAttributes:a)
        (s as NSString).draw(at:CGPoint(x:x-(centered ? d.width/2:0),y:y-d.height/2),withAttributes:a)
    }
    static func backdrop(_ art:AtticArt)->CGImage {
        let wallpaper=World.background(bare:true)
        return World.image(Int(w*2),Int(h*2)){c in
            let primary=ink(0x2c2838),light=ink(0x797483),gold=ink(0xd48b14)
            c.draw(wallpaper,in:World.rect(0,0,w,h))
            c.setFillColor(World.rgb(0x7571bb,0.075));c.fill(World.rect(0,0,w,h))
            c.setFillColor(World.rgb(0xffffff,0.07));c.fill(World.rect(0,h-32,w,32))
            c.setFillColor(World.rgb(0x060b2c,0.15));c.fill(World.rect(0,h-32,w,0.5))
            World.symbol(c,"apple.logo",22,h-16,15)
            World.type("访达",61,h-16,13,.bold)
            for (i,s) in ["文件","编辑","显示","前往","窗口","帮助"].enumerated() {
                World.type(s,108+CGFloat(i)*46,h-16,13)
            }
            for (name,x) in [("house.fill",683),("wifi",721),("battery.100",761),("magnifyingglass",800),("switch.2",833)] {
                World.symbol(c,name,CGFloat(x),h-16,13)
            }
            World.type("周四 20:46",902,h-16,13,.medium)
            for win in panes {
                c.saveGState()
                let a=win.box
                let clip=NSBezierPath(roundedRect:a,xRadius:16,yRadius:16)
                c.saveGState()
                c.setShadow(offset:CGSize(width:0,height:-8),blur:17,color:World.rgb(0x150b37,0.40))
                ink(0xeeeaf2,0.98).setFill();clip.fill()
                c.restoreGState()
                clip.addClip()
                c.translateBy(x:a.minX,y:a.minY)
                let size=a.size,bar=size.height-20
                let white=win.id==3 ? 0xfffdf9:0xfaf9fb
                c.setFillColor(World.rgb(white,0.97))
                c.fill(World.rect(0,0,size.width,size.height-39))
                for (i,color) in [0xff615a,0xffbd42,0x2ac940].enumerated() {
                    c.setFillColor(World.rgb(color));c.fillEllipse(in:World.circle(CGFloat(19+i*18),bar,5.7))
                }
                if win.id==1 {
                    text("海边小屋.png",size.width/2,bar,12.5,primary,.semibold,true)
                    art.symbol("square.and.arrow.up",size.width-47,bar,12,light)
                    art.symbol("ellipsis.circle",size.width-21,bar,12,light)
                    c.draw(art.room,in:World.rect(-4,0,size.width+8,size.height-39))
                } else if win.id==2 {
                    text("收藏夹",size.width/2,bar,13,primary,.semibold,true)
                    art.symbol("square.grid.2x2",size.width-51,bar,12,light)
                    art.symbol("magnifyingglass",size.width-22,bar,12,light)
                    let groups:[(String,UTType)]=[("照片",.folder),("海风手记",.plainText),("录音",.audio)]
                    for (i,pair) in groups.enumerated() {
                        let x=CGFloat(51+i*81)
                        let icon=NSWorkspace.shared.icon(for:pair.1)
                        icon.draw(in:World.rect(x-25,59,50,50))
                        text(pair.0,x,47,11,primary,.medium,true)
                    }
                    c.setFillColor(World.rgb(0x221c38,0.12));c.fill(World.rect(0,24,size.width,0.5))
                    text("3 个项目",size.width/2,12,10.5,light,.regular,true)
                } else {
                    art.symbol("checklist",size.width-83,bar,13,gold)
                    art.symbol("square.and.arrow.up",size.width-52,bar,13,gold)
                    art.symbol("square.and.pencil",size.width-21,bar,13,gold)
                    text("今夜的小事",22,142,19,primary,.bold)
                    let tasks=["给小屋点一盏灯","趁月亮还在，去兜风","记得回家"]
                    for (i,line) in tasks.enumerated() {
                        let y=CGFloat(103-i*32)
                        let checked=i==0
                        art.symbol(checked ? "checkmark.circle.fill":"circle",31,y,15,checked ? gold:ink(0xc2bdc1))
                        if checked {art.symbol("checkmark",31,y,9,.white)}
                        text(line,49,y,13.5,checked ? light:primary,.regular)
                    }
                }
                c.restoreGState()
                ink(0xffffff,0.64).setStroke();clip.lineWidth=0.8;clip.stroke()
            }
        }
    }
}
