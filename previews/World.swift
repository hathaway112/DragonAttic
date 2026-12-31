import AppKit
import CoreGraphics

enum World {
    static let W:CGFloat = 768, H:CGFloat = 480
    static let pp:Int = 2, fps = 60, frames = 900
    static let sw = Int(W)*pp, sh = Int(H)*pp
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static let files = URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("build/previews")
    static let note = files.appendingPathComponent("海风手记.txt")
    static func rgb(_ i:Int, _ a:CGFloat=1) -> CGColor {
        CGColor(srgbRed:CGFloat((i>>16)&255)/255,green:CGFloat((i>>8)&255)/255,blue:CGFloat(i&255)/255,alpha:a)
    }
    static func point(_ x:CGFloat,_ y:CGFloat)->CGPoint{ CGPoint(x:x,y:y) }
    static func circle(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) -> CGRect{CGRect(x:x-r,y:y-r,width:r*2,height:r*2)}
    static func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->CGRect{ CGRect(x:x,y:y,width:w,height:h) }
    static func section(_ f:CGFloat,_ a:CGFloat,_ b:CGFloat)->CGFloat{ min(1,max(0,(f-a)/(b-a))) }
    static func curve(_ f:CGFloat,_ a:CGFloat,_ b:CGFloat)->CGFloat{ let p=section(f,a,b);return p*p*(3-2*p) }
    static func colorfade(_ colors:[CGColor])->CGGradient{ CGGradient(colorsSpace:space,colors:colors as CFArray,locations:nil)! }
    static func shine(_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ color:Int,_ intensity:CGFloat){
        let pt=point(x,y)
        c.drawRadialGradient(colorfade([rgb(color,intensity),rgb(color,0)]), startCenter:pt,startRadius:0,endCenter:pt,endRadius:radius,options:[])
    }
    static func image(_ w:Int=sw,_ h:Int=sh,_ work:(CGContext)->Void) -> CGImage {
        let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x:CGFloat(pp),y:CGFloat(pp))
        canvas(c,work)
        return c.makeImage()!
    }
    static func canvas(_ c:CGContext,_ work:(CGContext)->Void) {
        let n=NSGraphicsContext(cgContext:c,flipped:false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=n
        c.saveGState();work(c);c.restoreGState()
        NSGraphicsContext.restoreGraphicsState()
    }
    static func symbol(_ c:CGContext,_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat) {
        let spec=NSImage.SymbolConfiguration(pointSize:size,weight:.semibold).applying(.init(paletteColors:[.white]))
        if let im=NSImage(systemSymbolName:s,accessibilityDescription:nil)?.withSymbolConfiguration(spec){
            im.draw(in:rect(x-im.size.width/2,y-im.size.height/2,im.size.width,im.size.height), from:.zero,operation:.sourceOver,fraction:1)
        }
    }
    static func type(_ s:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight = .medium,_ a:CGFloat=1) {
        let attr: [NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:NSColor.white.withAlphaComponent(a)]
        let d=(s as NSString).size(withAttributes:attr)
        (s as NSString).draw(at:point(x-d.width/2,y-d.height/2),withAttributes:attr)
    }
    static func background(bare:Bool=false)->CGImage {
        image { c in
            var seed:UInt64=474357
            func rand()->CGFloat {
                seed = seed &* 2862933555777941757 &+ 3037000493
                return CGFloat(seed>>32)/CGFloat(UInt32.max)
            }
            let horizon:CGFloat=152
            let sky=colorfade([rgb(0x142356),rgb(0x544993),rgb(0x997bc1),rgb(0xffb0ac)])
            c.drawLinearGradient(sky,start:point(0,H),end:point(0,horizon-20),options:[.drawsAfterEndLocation])
            shine(c,121,329,200,0xccaaff,0.21)
            shine(c,568,156,225,0xff9278,0.29)
            c.setFillColor(rgb(0xffdfaa,0.14))
            for _ in 0..<195 {
                let x=rand()*W,y=rand()*228+220,r=rand()*0.92+0.22
                c.setFillColor(rgb(0xfff9da,(0.24+rand()*0.61)*min(1,(y-220)/155)))
                c.fillEllipse(in:circle(x,y,r))
                if r>1.01 { shine(c,x,y,5,0xfffafa,0.3) }
            }
            let moon=point(97,355)
            shine(c,moon.x,moon.y,108,0xffcfcc,0.28)
            shine(c,moon.x,moon.y,45,0xffdfab,0.26)
            c.saveGState()
            c.translateBy(x:moon.x,y:moon.y)
            c.rotate(by:0.41)
            c.setFillColor(rgb(0xffedc6))
            c.move(to:point(0,25))
            c.addCurve(to:point(0,-25),control1:point(-33.25,25),control2:point(-33.25,-25))
            c.addCurve(to:point(0,25),control1:point(-18,-15),control2:point(-18,15)); c.fillPath()
            c.restoreGState()
            for _ in 0..<26 {
                let x=rand()*W,y=rand()*92+183
                let w=rand()*130+16
                c.setFillColor(rgb(0xffd4d0,0.065))
                c.fillEllipse(in:rect(x,y,w,0.8+rand()*2))
            }
            func ridge(_ points:[CGPoint], _ col:Int,_ low:CGFloat){
                let p=CGMutablePath()
                p.move(to:point(points.first!.x,low))
                p.addLine(to:points.first!)
                for i in 1..<points.count {
                    let a=points[i-1],b=points[i]
                    let phase=(a.x+b.x)/200
                    for x in stride(from:a.x+1,through:b.x,by:1) {
                        let f=(x-a.x)/(b.x-a.x)
                        let y=a.y*(1-f)+b.y*f + sin(f * .pi)*(sin(x*0.18+phase)*1.2 + sin(x*0.097+phase+4)*3.2) + (rand()-0.5)*1.1
                        p.addLine(to:point(x,y))
                    }
                }
                p.addLine(to:point(points.last!.x,low));p.closeSubpath()
                c.addPath(p);c.setFillColor(rgb(col));c.fillPath()
            }
            ridge([point(0,244),point(97,192),point(160,209),point(173,205),point(260,232),point(278,219),point(345,181),point(412,217),point(463,185),point(521,206),point(619,229),point(643,215),point(701,248),point(768,222)],0xa277a4,horizon)
            ridge([point(0,228),point(33,232),point(77,211),point(117,203),point(245,163),point(331,184),point(366,178),point(475,155),point(581,202),point(608,218),point(631,212),point(683,193),point(768,222)],0x78649a,horizon)
            let sea=colorfade([rgb(0xe49fbd),rgb(0x8d7dba),rgb(0x414e90),rgb(0x27265a)])
            c.drawLinearGradient(sea,start:point(0,horizon),end:.zero,options:[])
            for _ in 0..<650 {
                let x=rand()*W,y=rand()*horizon
                let w=rand()*26*(1.3-y/146)+1
                c.setFillColor(rgb(0xffddcf,rand()*0.19))
                c.fillEllipse(in:rect(x,y,w,0.28+rand()*0.65))
            }
            ridge([point(0,260),point(35,226),point(69,211),point(111,185),point(159,176),point(247,138),point(269,132)],0x514c86,131)
            ridge([point(424,143),point(479,161),point(528,175),point(595,213),point(622,206),point(656,216),point(737,249),point(768,261)],0x514177,142)
            ridge([point(0,208),point(87,146),point(142,127),point(191,105),point(238,101)],0x383767,98)
            ridge([point(512,121),point(605,157),point(713,184),point(768,228)],0x3b3468,120)
            for _ in 0..<92 {
                let x=rand()*180+8,y=rand()*(178-x*0.35-108)+105
                c.setFillColor(rgb(0xffbb86,rand()*0.75))
                c.fillEllipse(in:circle(x,y,rand()*0.89+0.25))
                shine(c,x,y,4,0xff914c,0.12)
            }
            for _ in 0..<110 {
                let x=rand()*171+580,y=rand()*(x-551)*0.41+124
                c.setFillColor(rgb(0xffb286,rand()*0.95))
                c.fillEllipse(in:circle(x,y,rand()*0.78+0.25))
            }
            func pine(_ x:CGFloat,_ y:CGFloat,_ h:CGFloat,_ col:Int) {
                c.saveGState()
                c.translateBy(x:x,y:y);c.scaleBy(x:h/100,y:h/100)
                c.setFillColor(rgb(col));c.fill(rect(-1,0,2,90))
                for i in 0..<13 {
                    let z=CGFloat(i)*6.5+10
                    let w=(17.5-CGFloat(i))*((rand()+2)/3)
                    c.move(to:point(0,z+12));c.addLine(to:point(-w,z-6))
                    c.addLine(to:point(0,z-2));c.addLine(to:point(w,z-5));c.fillPath()
                }
                c.restoreGState()
            }
            ridge([point(0,122),point(84,90),point(130,71),point(282,33),point(422,6),point(582,52),point(677,97),point(768,143)],0x201f4d,-1)
            for _ in 0..<120 {
                let x=rand()*172,z=rand()*60+15
                pine(x,98-x*0.34,z,0x201f4d)
                pine(W-x,120-x*0.45,z*1.4,0x201f4d)
            }
            ridge([point(0,60),point(56,53),point(115,27),point(233,-2),point(503,-5),point(656,22),point(768,62)],0x131736,-3)
            for _ in 0..<72 {
                let x=rand()*122,z=rand()*106+15
                pine(x,32-x*0.28,z,0x131736)
                pine(W-x,35-x*0.31,z*1.4,0x131736)
            }
            if bare {return}
            c.setFillColor(rgb(0xffffff,0.065));c.fill(rect(0,H-32,W,32))
            c.setFillColor(rgb(0x11132c,0.15));c.fill(rect(0,H-32,W,0.6))
            c.setFillColor(rgb(0x000000))
            c.addPath(CGPath(roundedRect:rect(W/2-89.5,H-32,179,59),cornerWidth:10,cornerHeight:10,transform:nil))
            c.fillPath()
            c.setFillColor(rgb(0x191a2b))
            c.fillEllipse(in:circle(384,H-16,3.2))
            c.setFillColor(rgb(0x33355c));c.fillEllipse(in:circle(385,H-15.5,0.8))
            symbol(c,"apple.logo",21,H-16,15)
            type("访达",60,H-16,13,.bold)
            for (i,item) in ["文件","编辑","显示","前往"].enumerated(){type(item,CGFloat(103+i*42),H-16,13)}
            symbol(c,"house.fill",530,H-16,12)
            symbol(c,"wifi",591,H-16,13)
            symbol(c,"magnifyingglass",618,H-16,12)
            symbol(c,"switch.2",645,H-16,13)
            c.setFillColor(rgb(0x4e4788,0.10));c.fill(rect(0,0,W,H-32))
            c.saveGState()
            c.setShadow(offset:CGSize(width:0,height:-1.5),blur:2,color:rgb(0x100a34,0.93))
            let icon=NSWorkspace.shared.icon(forFile:note.path)
            icon.draw(in:rect(691,293,50,50))
            type("海风手记.txt",716,284,11.5,.semibold)
            c.restoreGState()
        }
    }
    static func writePNG(_ im:CGImage,_ file:String) {
        let rep=NSBitmapImageRep(cgImage:im)
        try! rep.representation(using:.png,properties:[:])!.write(to:files.appendingPathComponent(file))
    }
}
