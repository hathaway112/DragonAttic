import AppKit
import CoreText
import ImageIO

private let space=CGColorSpace(name:CGColorSpace.sRGB)!
func ink(_ hex:Int,_ a:CGFloat=1)->NSColor {
    NSColor(srgbRed:CGFloat((hex>>16)&255)/255, green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:a)
}
private func roundBox(_ rect:CGRect, _ radius:CGFloat, _ color:NSColor, _ line:NSColor?=nil) {
    let p=NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius)
    color.setFill();p.fill()
    if let line {line.setStroke();p.lineWidth=0.8;p.stroke()}
}
@discardableResult
private func label(_ str:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor,_ weight:NSFont.Weight = .medium,center:Bool=false, max:CGFloat=1000)->CGFloat {
    let style=NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingMiddle
    style.alignment = center ? .center:.left
    let at:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color,.paragraphStyle:style]
    let s=str as NSString
    let measure=s.size(withAttributes:at)
    let width=min(max,ceil(measure.width)+2)
    s.draw(in:CGRect(x:center ? x-width/2:x,y:y-ceil(measure.height)/2,width:width,height:ceil(measure.height)+1),withAttributes:at)
    return width
}
private func diamond(_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:NSColor) {
    c.setFillColor(color.cgColor)
    c.move(to:CGPoint(x:x,y:y+r*1.15))
    for d in [(0.85,0.0),(0.0,-1.15),(-0.85,0.0),(0.0,1.15)] {
        c.addQuadCurve(to:CGPoint(x:x+d.0*r,y:y+d.1*r),control:CGPoint(x:x,y:y))
    }
    c.fillPath()
}
private func dot(_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ color:NSColor) {
    c.setFillColor(color.cgColor)
    c.fillEllipse(in:CGRect(x:x-r,y:y-r,width:r*2,height:r*2))
}
private func haze(_ color:Int,_ a:CGFloat)->CGGradient {
    CGGradient(colorsSpace:space,colors:[ink(color,a).cgColor,ink(color,0).cgColor] as CFArray,locations:nil)!
}
private func glow(_ c:CGContext,_ g:CGGradient,_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) {
    let m=CGPoint(x:x,y:y)
    c.drawRadialGradient(g,startCenter:m,startRadius:0,endCenter:m,endRadius:r,options:[])
}

final class AtticArt {
    let room:CGImage
    private let roomAt2x:CGImage
    private let roomFade=CGGradient(colorsSpace:space,colors:[ink(0x211a31).cgColor,ink(0x151020).cgColor,ink(0x000000).cgColor] as CFArray,locations:[0,0.38,1])!
    let portraits:[CGImage]
    let sprites:[[CGImage]]
    var litFrames=[Int:CGImage]()
    var runnerLines=[String:CTLine]()
    let moonGlow=haze(0xffd499,0.42), violet=haze(0x9e76ff,0.32)
    let cream=ink(0xffecbc),soft=ink(0xd1c9eb),lilac=ink(0xd8bcff)
    var marks=[String:NSImage]()
    var spots=[Spot]()
    static let roomRect=CGRect(x:12,y:121,width:444,height:222)
    static let shelfRect=CGRect(x:15,y:12,width:438,height:68)
    init(resources:URL) {
        func load(_ file:String)->CGImage {
            let url=resources.appendingPathComponent(file+".png")
            let src=CGImageSourceCreateWithURL(url as CFURL,nil)!
            return CGImageSourceCreateImageAtIndex(src,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)!
        }
        let backdrop=load("Attic")
        room=backdrop
        // Downsample the static artwork once, before the first animated frame.
        let paper=CGContext(data:nil,width:888,height:444,bitsPerComponent:8,bytesPerRow:0,
                            space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        paper?.interpolationQuality = .high
        paper?.draw(backdrop,in:CGRect(x:0,y:0,width:888,height:444))
        roomAt2x=paper?.makeImage() ?? backdrop
        let panel=load("Poses")
        portraits=(0..<6).map { i in panel.cropping(to:CGRect(x:512*(i%3),y:512*(i/3),width:512,height:512))! }
        let dragon=load("Dragon")
        var atlas=[[CGImage]]()
        for (i,n) in [7,8,8,4,5,8,6,6,6,8,8].enumerated() {
            var row=[CGImage]()
            for j in 0..<n {
                row.append(dragon.cropping(to:CGRect(x:j*192,y:i*208,width:192,height:208))!)
            }
            atlas.append(row)
        }
        sprites=atlas
    }
    // Resolve fonts and system symbols before the first timed transition.
    // Otherwise the first room frame can stall while AppKit loads the glyphs.
    func prepareRoom(_ h:Home) {
        guard let bitmap=CGContext(data:nil,width:936,height:772,bitsPerComponent:8,bytesPerRow:0,
                                   space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {return}
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState();spots.removeAll(keepingCapacity:true)}
        bitmap.scaleBy(x:2,y:2)
        NSGraphicsContext.current=NSGraphicsContext(cgContext:bitmap,flipped:false)
        drawRoom(h,bitmap,CGRect(x:0,y:0,width:468,height:386))
        let island=Anchor(middle:234,edge:354,width:179,band:32,scale:2)
        drawNotch(h,bitmap,island.pose(.peek),island.pose(.peek).span)
        symbol("heart.fill",222,155,9,ink(0xff95c9))
        // These symbols appear only after the first audio/power poll.
        // Resolve the 2× glyphs now, outside the first reveal.
        for size:CGFloat in [9,10,11,12] {symbol("music.note",388,111,size,cream)}
        for battery in ["battery.100.bolt","battery.25","battery.50","battery.100"] {
            symbol(battery,293,363,13,soft)
        }
    }
    func symbol(_ name:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:NSColor) {
        let key="\(name)-\(size)-\(color)"
        let icon:NSImage
        if let cached=marks[key] {icon=cached}
        else {
            let config=NSImage.SymbolConfiguration(pointSize:size,weight:.semibold).applying(.init(paletteColors:[color]))
            guard let source=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(config) else {return}
            icon=source;marks[key]=source
        }
        let s=icon.size
        icon.draw(in:NSRect(x:x-s.width/2,y:y-s.height/2,width:s.width,height:s.height))
    }
    func hit(_ point:CGPoint)->Spot? {spots.last{ $0.rect.contains(point) }}
    private func spot(_ rect:NSRect,_ action:Place,_ help:String) {spots.append(Spot(rect:rect,action:action,help:help))}
    func render(_ h:Home, in c:CGContext, anchor:Anchor, frame:CGRect, pose p:IslandPose) {
        c.saveGState()
        c.interpolationQuality = .high
        spots=[]
        let silhouette=anchor.outline(p,in:frame)
        c.addPath(silhouette)
        c.setFillColor(NSColor.black.cgColor)
        c.fillPath()
        c.addPath(silhouette); c.clip()

        let center=anchor.middle-frame.minX
        let ledge=anchor.edge-frame.minY
        // Nothing visual is ever hidden behind the lens. The top of the black
        // surface is intentionally uniform, even during a reversal in flight.
        c.clip(to:CGRect(x:0,y:0,width:frame.width,height:ledge))
        let roomAmount=min(1,max(0,(p.room-0.28)/0.72))
        if p.room < 0.55 {
            c.saveGState()
            c.translateBy(x:center-p.span/2,y:ledge-min(p.depth,58))
            if p.room>0 {
                c.setAlpha(max(0,1-p.room/0.55))
                c.beginTransparencyLayer(auxiliaryInfo:nil)
            }
            drawNotch(h,c,p,anchor.pose(.peek).span)
            if p.room>0 {c.endTransparencyLayer()}
            c.restoreGState()
        }
        if roomAmount>0 {
            c.saveGState()
            let roomTop=ledge-(anchor.hasCutout ? 6:0)
            c.translateBy(x:center-234,y:roomTop-386+14*(1-roomAmount))
            if roomAmount<1 {c.setAlpha(roomAmount);c.beginTransparencyLayer(auxiliaryInfo:nil)}
            drawRoom(h,c,CGRect(x:0,y:0,width:468,height:386))
            if roomAmount<1 {c.endTransparencyLayer()}
            c.restoreGState()
        }
        c.restoreGState()
    }
    private func wave(_ h:Home,_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ intensity:CGFloat) {
        let t=h.clock, weight=h.pulse
        for i in 0..<5 {
            let a=Double(i)
            let taper:CGFloat=[0.52,0.82,1,0.82,0.52][i]
            let strength=0.27+0.24*(1+sin(t*6.4+a*2.1))+0.45*weight
            let height=3+taper*12*strength
            roundBox(CGRect(x:x+(a-2)*3.9-1.08,y:y-height*0.5,width:2.16,height:height),
                     1.08,ink(0xd3bdff,intensity*(1-0.06*abs(a-2))))
        }
    }
    static let previewLead: CGFloat=66, previewTail: CGFloat=35, subtitleSize: CGFloat=11.5
    private func drawNotch(_ h:Home,_ c:CGContext,_ p:IslandPose,_ openWidth:CGFloat) {
        let t=h.clock, w=p.span
        let f=p.detail
        let y=min(58,p.depth)*0.5
        let face=h.face
        let music=face == .headset
        let show=1-p.small
        // Fade a visible portrait into the slit. When leaving the full room
        // the portrait was never visible, so don't flash one on the way out.
        if h.away && (h.outing != .departing || p.room>0) {
            let pulse=0.5+0.5*sin(t*5.2)
            if p.small>0 {
                let x=w/2-28+56*(h.returning ? 1-pulse:pulse)
                roundBox(CGRect(x:w/2-30,y:y-1,width:60,height:2),1,ink(0xc6aaff,p.small*0.55))
                diamond(c,x,y,3.2,ink(0xffedbd,p.small))
            }
            if show>0 && p.room==0 {
                c.saveGState()
                c.setAlpha(show)
                symbol("figure.run",w/2-51,y,13,lilac)
                label(h.returning ? "正在回家":"叫龙娘回家",w/2+1,y,12.5,.white,.medium,center:true)
                symbol("arrow.uturn.backward",w/2+53,y,11,soft)
                c.restoreGState()
            }
            return
        }
        if p.small>0 {
            roundBox(NSRect(x:w/2-13,y:max(2.5,y-1.25),width:26,height:2.5),
                     1.25,(h.shelf.isEmpty ? soft:cream).withAlphaComponent(p.small*0.7))
        }
        if show<0.001 {return}
        let x=w/2+(33.5-w/2)*f
        let ay=y-0.25+(music ? 0.85*(h.pulse-0.45):sin(t*1.72)*0.6)
        let size=(36+14*f)*(0.86+0.14*show)
        c.saveGState()
        c.setAlpha(show*0.34)
        glow(c,violet,x,3,55)
        c.restoreGState()
        // One avatar travels between the center and the lead position.
        c.saveGState()
        c.setAlpha(show)
        portrait(h,c,x:x,y:ay,length:size)
        c.restoreGState()
        let wings=show*max(0,1-f*3.4)
        let half=min(49,w*0.28)
        if wings>0 {
            c.saveGState()
            c.setAlpha(wings)
            let xl=w/2-half, xr=w/2+half
            if !h.shelf.isEmpty {
                let n=h.shelf.count
                let str=n>99 ? "99+":String(n)
                let bw:CGFloat=n<10 ? 19:n<100 ? 24:31
                roundBox(CGRect(x:xl-bw*0.5,y:y-9,width:bw,height:18),9,ink(0x392b51))
                label(str,xl,y,11,ink(0xeadfff),.semibold,center:true)
            } else {
                diamond(c,xl-1.5,y-1+sin(t*2)*0.75,5.8,lilac)
                diamond(c,xl+5,y+5.5,2.4,cream)
            }
            if face == .nap {
                label("z",xr-3.5,y-2.5+1.3*cos(t*2.3),9,soft,.bold,center:true)
                label("Z",xr+3,y+4+1.4*cos(t*2.3+0.5),10,lilac,.bold,center:true)
            } else if !music {
                diamond(c,xr+1.5,y+1+sin(t*1.85)*0.75,5.7,cream)
                diamond(c,xr-5,y-5.5,2.4,lilac)
            }
            c.restoreGState()
        }
        let tail=w-21
        let waveX=(w/2+half)*(1-f)+tail*f
        if music {wave(h,c,waveX,y,show)}
        let info=max(0,min(1,(f-0.54)/0.46))*show
        if info>0 {
            // Set type once at its resting width. Animating that width directly
            // causes the middle ellipsis to flicker as each new glyph fits.
            let lines=h.compactLines
            let tx=max(Self.previewLead,x+size/2+7)
            let end:CGFloat=music ? Self.previewTail+(tail-waveX):19
            let available=openWidth-Self.previewLead-end
            let factor=min(1,(w-tx-end)/available)
            let opacity=info*info*(3-2*info)
            c.saveGState()
            c.setAlpha(opacity)
            c.translateBy(x:tx,y:y+0.25)
            c.scaleBy(x:factor,y:factor)
            label(lines.0,0,9,13.5,.white,.semibold,max:openWidth-Self.previewLead-44)
            label(lines.1,0,-9.5,Self.subtitleSize,ink(0xc6c2ce),.medium,max:available)
            c.restoreGState()
            if !music && !h.dragging {
                c.saveGState()
                c.setAlpha(opacity)
                symbol("chevron.right",tail,y+9,10,ink(0xafaab8))
                c.restoreGState()
            }
        }
    }
    private func portrait(_ h:Home,_ c:CGContext,x:CGFloat,y:CGFloat,length:CGFloat) {
        let pose=h.face
        c.saveGState()
        c.translateBy(x:x,y:y)
        if pose == .headset {
            let wave=sin(h.beat*Double.pi)
            c.rotate(by:wave*(h.localMusic ? 0.046+0.15*h.pulse:0.119))
        } else if pose == .files && h.speaking {
            c.rotate(by:sin(h.delta*17)*exp(-h.delta*3.2)*0.24)
        }
        c.draw(portraits[pose.rawValue],in:CGRect(x:-length/2,y:-length/2,width:length,height:length))
        c.restoreGState()
    }
    private func drawRoom(_ h:Home,_ c:CGContext,_ r:CGRect) {
        c.drawLinearGradient(roomFade,start:.zero,end:CGPoint(x:0,y:375),options:[.drawsBeforeStartLocation])
        roundBox(CGRect(x:213,y:379,width:42,height:2.5),1.25,ink(0x756f83,0.60))
        symbol("moon.stars.fill",29,363,14.5,cream)
        label("白龙小屋",46,363,15,.white,.semibold)
        if let battery=h.reading.battery {
            let icon=h.reading.charging ? "battery.100.bolt":battery<=20 ? "battery.25":battery<=60 ? "battery.50":"battery.100"
            let cc=h.low ? ink(0xff9988):soft
            symbol(icon,293,363,13,cc)
            label("\(battery)%",308,363,12,cc)
        }
        spot(NSRect(x:12,y:346,width:100,height:34),.title,"收起小屋")
        spot(NSRect(x:190,y:376,width:88,height:10),.title,"收起小屋")
        func play(_ x:CGFloat,_ action:Place,_ icon:String,_ title:String,_ hint:String) {
            let button=CGRect(x:x,y:350,width:75,height:26)
            let active=h.hovered == action
            let accent=action == .parkour ? cream:lilac
            roundBox(button,13,ink(active ? 0x503b63:0x282133),accent.withAlphaComponent(active ? 0.6:0.22))
            symbol(icon,x+16,363,12,accent)
            label(title,x+28,363,12,ink(0xf8ecff),.semibold)
            spot(button,action,hint)
        }
        play(116,.parkour,"figure.run","去跑酷","⌥ 点刘海出门。试试拖走脚下的窗口。")
        play(197,.chase,"cursorarrow.motionlines","抓鼠标","⇧ 点刘海也可以。抱紧后左右晃动鼠标就能甩开。")
        func top(_ x:CGFloat,_ action:Place,_ icon:String,_ hint:String,_ active:Bool=false) {
            let box=CGRect(x:x-15,y:349,width:30,height:28)
            spot(box,action,hint)
            if h.hovered == action || active {roundBox(box,13,ink(0xffffff,0.13))}
            symbol(icon,x,363,13,active ? cream : .white)
        }
        top(367,.pin,h.pinned ? "pin.fill":"pin",h.pinned ? "取消固定":"固定小屋",h.pinned)
        top(403,.more,"ellipsis","更多选项和退出")
        top(439,.fold,"chevron.up","收起小屋")
        scene(h,c,Self.roomRect)
        footer(h,c)
        if h.dragging {
            let overlay=r.insetBy(dx:3,dy:3)
            roundBox(overlay,25,ink(0x0e0823,0.75),ink(0xdbc2ff))
            portrait(h,c,x:234,y:234,length:141)
            label("松开就交给本龙啦",234,132,18,.white,.semibold,center:true)
            label("只暂存文件位置，原件留在原处",234,104,13,soft,center:true)
        }
    }
    private func scene(_ h:Home,_ c:CGContext,_ r:CGRect) {
        let t=h.clock
        c.saveGState()
        let crop=NSBezierPath(roundedRect:r,xRadius:18,yRadius:18)
        crop.addClip()
        c.draw(roomAt2x,in:r)
        c.translateBy(x:r.minX,y:r.minY)
        let area=NSRect(origin:.zero,size:r.size)
        if h.sleeping {
            ink(0x0a0a39,0.57).setFill();area.fill()
            glow(c,violet,51,158,120)
        } else {
            glow(c,moonGlow,361,109,48+sin(t*1.6)*3)
            for p in [(59.0,216.0),(105,201),(154,203),(318,213),(336,199),(413,189)] {
                glow(c,moonGlow,p.0,p.1,13+3*sin(p.0+t*2.1))
            }
        }
        for i in 0..<29 {
            let phase=CGFloat(i)*1.94
            let x=237+207*cos(phase*2.76)+4*sin(t*0.6+phase)
            let y=(phase*93+t*(2.2+cos(phase))).truncatingRemainder(dividingBy:206)+8
            let a=0.35+0.28*sin(t*1.55+phase)
            if i%5==0 {diamond(c,x,y,2.6,ink(0xffedbf,a))}
            else {dot(c,x,y,0.85,ink(0xffefc8,a))}
        }
        let bob=sin(t*2.25)*1.7
        let light=h.sleeping ? 0.73:1.0
        let leap=h.fullBody && h.speaking && h.activity == .leap ? Self.leap(at:h.delta):nil
        let lift=leap?.height ?? 0
        c.setFillColor(ink(0x332354,0.32-0.005*lift).cgColor)
        c.fillEllipse(in:CGRect(x:163+0.4*lift,y:27,width:118-0.8*lift,height:15))
        if h.fullBody {
            let animation=leap.map{(4,$0.cell)} ?? actionFrame(h)
            let frame=sprites[animation.0][animation.1]
            let y=21+bob+lift-(leap?.inset ?? 0)*(146.0/192.0)
            c.draw(frame,in:NSRect(x:149,y:y,width:146,height:158.16))
        } else {
            var d:CGFloat=0
            if h.face == .headset {d=h.pulse*9+3*sin(h.beat*Double.pi*2)}
            if h.face == .nap || h.face == .moon {
                roundBox(CGRect(x:143,y:23,width:158,height:28),14,ink(0xb6a0de),ink(0xeadbf4))
                roundBox(CGRect(x:147,y:27,width:150,height:23),11.5,ink(0xd1b6f3))
            }
            c.saveGState();c.setAlpha(light)
            portrait(h,c,x:222,y:(h.face == .nap ? 89:97)+bob+d,length:h.face == .nap ? 128:143)
            c.restoreGState()
        }
        let diff=t-h.sparksAt
        if diff<2.7 {
            for i in 0..<19 {
                let j=CGFloat(i),dt=diff-0.024*j
                if dt<0 || dt>2 {continue}
                let a=1-dt*0.5
                if h.activity == .stars {
                    let x=30+((j*17).truncatingRemainder(dividingBy:86))+dt*90
                    let y=219-((j*13).truncatingRemainder(dividingBy:77))-dt*66
                    c.setLineWidth(0.9);c.setStrokeColor(ink(0xffefbc,a*0.61).cgColor)
                    c.move(to:CGPoint(x:x-17,y:y+12));c.addLine(to:CGPoint(x:x,y:y));c.strokePath()
                    diamond(c,x,y,4.9*a,ink(0xfff0c0,a))
                } else {
                    let x=222+cos(j*4.13)*(34+75*dt)
                    let y=118+sin(j*5.1)*22+dt*73-12*dt*dt
                    if i%3==0 {symbol("heart.fill",x,y,9,ink(0xff95c9))}
                    else {diamond(c,x,y,6*a,ink(0xffe9ac,a))}
                }
            }
        }
        if h.music && !h.sleeping {
            for i in 0...3 {
                let p=(t*0.42+Double(i)/4).truncatingRemainder(dividingBy:1)
                symbol("music.note",388+sin(p*5)*10,111+p*65,9+CGFloat(i),cream)
            }
        }
        func region(_ action:Place,_ rect:NSRect,_ hint:String) {
            spot(rect.offsetBy(dx:r.minX,dy:r.minY),action,hint)
            if h.hovered == action && !h.dragging {
                glow(c,moonGlow,rect.midX,rect.midY,min(37,rect.width*0.61))
                diamond(c,rect.midX+min(29,rect.width*0.34),rect.midY+16,5,cream)
            }
        }
        region(.window,CGRect(x:4,y:47,width:121,height:150),"对着月亮许愿")
        region(.pet,CGRect(x:146,y:19,width:149,height:153),"摸摸龙娘")
        region(.lamp,CGRect(x:333,y:88,width:40,height:55),"开关蘑菇灯")
        region(.radio,CGRect(x:373,y:86,width:32,height:42),"打开音乐盒")
        region(.bed,CGRect(x:405,y:0,width:39,height:131),h.sleeping ? "起床":"晚安")
        let over=h.hovered
        let caption:String
        if over == .parkour {caption=h.windowPhysics ? "等我站稳，试试把窗户抽走！":"我去窗沿上跑一圈！点刘海叫我回来。"}
        else if over == .chase {caption="等我抱紧了，再晃两下鼠标！"}
        else if h.speaking {caption=h.message}
        else if over == .window {caption="要不要向月亮许个愿？"}
        else if over == .lamp || over == .bed {caption=h.sleeping ? "点灯叫醒本龙。":"困了？点台灯就可以睡啦。"}
        else if over == .radio {caption="叮，点我打开音乐盒。"}
        else if h.sleeping {caption="Z z z …"}
        else if h.music {caption="♪  跟着节拍摇一摇  ♪"}
        else {caption=["点点我的头，或者看看窗外。","蘑菇灯和收音机都能点哦。","你的文件，本龙替你拿着。"][Int(t/10)%3]}
        let s=NSFont.systemFont(ofSize:12.7,weight:.medium)
        let w=min(362,ceil((caption as NSString).size(withAttributes:[.font:s]).width)+27)
        roundBox(CGRect(x:222-w/2,y:178,width:w,height:29),14.5,ink(0x241a34,0.82),ink(0xffe4e4,0.29))
        label(caption,222,192.5,12.7,.white,.medium,center:true,max:w-12)
        let buttons:[(CGFloat,Place,String,String)]=[(15,.window,"sparkles","许愿"),(349,.lamp,h.sleeping ? "sun.max.fill":"moon.fill",h.sleeping ? "开灯":"熄灯")]
        for (x,a,icon,title) in buttons {
            let b=CGRect(x:x,y:13,width:79,height:28)
            roundBox(b,14,ink(0x241835,h.hovered == a ? 0.92:0.69),ink(0xffdeec,0.32))
            symbol(icon,x+19,27,12,cream);label(title,x+33,27,12.5,.white,.medium)
            spot(b.offsetBy(dx:r.minX,dy:r.minY),a,title)
        }
        c.restoreGState()
        ink(0xffe0cc,0.27).setStroke();crop.lineWidth=0.9;crop.stroke()
    }

    // Flight is time-based while the atlas supplies the distinct takeoff,
    // airborne and landing drawings. Cancel their built-in vertical travel.
    static func leap(at seconds:Double)->(cell:Int,height:CGFloat,inset:CGFloat)? {
        guard seconds>=0,seconds<1.68 else {return nil}
        let phase=seconds.truncatingRemainder(dividingBy:0.84)
        let q=max(0,min(1,(phase-0.12)/0.59))
        let cell=q==0 ? 0:q<0.27 ? 1:q<0.73 ? 2:q<1 ? 3:4
        let peak:CGFloat=seconds<0.84 ? 25:29
        return (cell,4*peak*q*(1-q),[0,19,34,19,0][cell])
    }
    private func actionFrame(_ h:Home)->(Int,Int) {
        if h.speaking {
            let i=max(0,Int(h.delta*7))
            let row:Int, play:[Int]
            switch h.activity {
            case .hello:row=3;play=[0,1,2,1,2,1,2,3,0]
            case .spin:row=7;play=[0,1,2,3,4,5,4,3,2,1,0]
            case .pat:row=6;play=[0,1,2,3,4,3,4,3,4,5]
            case .stars:row=3;play=[0,1,2,2,2,2,3,0]
            default:row=0;play=[]
            }
            if i<play.count {return (row,play[i])}
        }
        let idle=[0,0,0,0,0,0,1,2,2,3,4,5,6,6,6,6,6,6,6,6]
        return (0,idle[Int(h.clock*5)%idle.count])
    }
    private func footer(_ h:Home,_ c:CGContext) {
        let y:CGFloat=100
        let active=h.audioTab
        let first=active ? soft:.white, second=active ? NSColor.white:soft
        let n=h.shelf.count
        spot(CGRect(x:14,y:84,width:108,height:32),.shelf,"文件暂存架")
        symbol("tray.full.fill",30,y,13,first)
        label("暂存架",46,y,13,first,.semibold)
        roundBox(CGRect(x:90,y:91,width:25,height:18),9,ink(0xb38def,active ? 0.12:0.29))
        label(n>99 ? "99+":String(n),102.5,y,10.7,first,.semibold,center:true)
        symbol("music.note",142,y,13,second);label("音乐盒",155,y,13,second,.semibold)
        spot(CGRect(x:128,y:84,width:82,height:32),.music,"打开音乐盒")
        if h.music {
            for i in 0..<4 {
                let height=3+CGFloat(i%2)*2+9*abs(sin(h.clock*5+Double(i)))*(0.35+h.pulse)
                roundBox(CGRect(x:207+CGFloat(i)*4,y:y-height/2,width:2.5,height:height),1.25,lilac)
            }
        }
        if !active {
            if h.shelf.canUndo {
                spot(CGRect(x:370,y:84,width:44,height:32),.undo,"撤销最近一次暂存架变动")
                symbol("arrow.uturn.backward",392,y,13,soft)
            }
            spot(CGRect(x:416,y:83,width:40,height:33),.pick,"选择文件或文件夹暂存")
            symbol("plus.circle",436,y,17,lilac)
            if n==0 {
                let b=Self.shelfRect.insetBy(dx:2,dy:2)
                let p=NSBezierPath(roundedRect:b,xRadius:16,yRadius:16)
                ink(0xa088d0,0.08).setFill();p.fill()
                ink(0xbda6ea,h.hovered == .files ? 0.9:0.42).setStroke()
                p.lineWidth=1;p.setLineDash([5,4],count:2,phase:0);p.stroke()
                symbol("square.and.arrow.down",109,47,20,lilac)
                label("把文件拖到刘海，或点这里选择",133,55,13.5,.white,.medium)
                label("只暂存位置，原件留在原处",133,36,11.7,soft,.regular)
                spot(b,.files,"选择文件或文件夹")
            }
        } else {
            let b=Self.shelfRect.insetBy(dx:0,dy:2)
            roundBox(b,16,ink(0xc8aeff,0.10),ink(0xc8aeff,0.2))
            let on=h.localMusic || h.manual
            symbol("opticaldisc",49,46,23,lilac)
            label(h.musicName,72,55,13,.white,.semibold,max:204)
            label(h.localMusic ? "随本地音频强弱律动":h.manual ? "本次节奏保持五分钟":"播放器开启时自动摇摆",72,36,11.5,soft,.regular,max:210)
            if h.localMusic {
                roundBox(CGRect(x:72,y:22,width:184,height:2),1,ink(0xffffff,0.2))
                roundBox(CGRect(x:72,y:22,width:184*h.audio.progress,height:2),1.2,lilac)
            }
            let options:[(Place,String,CGFloat,CGFloat)]=h.localMusic ? [(.stop,"停止播放",330,108)]:[(.tap,"打拍子",283,66),(on ? .stop:.pick,on ? "停止":"选歌播放",356,83)]
            for (a,title,x,w) in options {
                let b=NSRect(x:x,y:31,width:w,height:31)
                roundBox(b,15.5,ink(0xa986f8,h.hovered == a ? 0.53:0.25),ink(0xd7bdfa,0.37))
                label(title,b.midX,b.midY,12,.white,.medium,center:true)
                spot(b,a,title)
            }
        }
    }
}
