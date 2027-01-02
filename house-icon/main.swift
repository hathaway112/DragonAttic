import AppKit
import ImageIO
import UniformTypeIdentifiers

// Render at 2× and rasterize each icon representation from the same master.
// The optional character illustration is used as-is, clipped by the window.
let directory = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let defaultArt = "DragonMain.png"
let art = URL(fileURLWithPath:CommandLine.arguments.dropFirst().first ?? defaultArt)
guard let source = CGImageSourceCreateWithURL(art.absoluteURL as CFURL,nil),
      let dragon = CGImageSourceCreateImageAtIndex(source,0,nil) else {
    FileHandle.standardError.write(Data("重绘图标需要透明角色图片。请运行 zsh house-icon/build.sh /path/to/character.png。构建应用可直接使用附带的 AppIcon.icns。\n".utf8))
    exit(2)
}
let space = CGColorSpace(name:CGColorSpace.sRGB)!
func context(_ n:Int) -> CGContext {
    let c=CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.setLineJoin(.round)
    c.setLineCap(.round)
    return c
}
let c = context(2048)
c.scaleBy(x:2,y:2)
c.translateBy(x:0,y:1024)
c.scaleBy(x:1,y:-1)
func pt(_ x:CGFloat,_ y:CGFloat)->CGPoint { CGPoint(x:x,y:y) }
func color(_ hex:Int,_ a:CGFloat=1) -> CGColor {
    CGColor(srgbRed:CGFloat(hex>>16&255)/255,green:CGFloat(hex>>8&255)/255,blue:CGFloat(hex&255)/255,alpha:a)
}
func fill(_ p:CGPath,_ hex:Int,_ a:CGFloat=1) {
    c.setFillColor(color(hex,a));c.addPath(p);c.fillPath()
}
func stroke(_ p:CGPath,_ width:CGFloat,_ hex:Int,_ a:CGFloat=1) {
    c.setStrokeColor(color(hex,a));c.setLineWidth(width);c.addPath(p);c.strokePath()
}
func circle(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ hex:Int,_ a:CGFloat=1) {
    fill(CGPath(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2),transform:nil),hex,a)
}
func local(_ draw:()->Void) { c.saveGState();draw();c.restoreGState() }
func clipped(_ p:CGPath, _ draw:()->Void) { local{ c.addPath(p);c.clip();draw() } }
func gradient(_ start:CGPoint,_ end:CGPoint,_ colors:[CGColor]) {
    let g=CGGradient(colorsSpace:space,colors:colors as CFArray,locations:nil)!
    c.drawLinearGradient(g,start:start,end:end,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
}
func glow(_ x:CGFloat, _ y:CGFloat, _ r:CGFloat,_ hex:Int,_ a:CGFloat) {
    let g=CGGradient(colorsSpace:space,colors:[color(hex,a),color(hex,0)] as CFArray,locations:nil)!
    c.drawRadialGradient(g,startCenter:pt(x,y),startRadius:0,endCenter:pt(x,y),endRadius:r,options:[])
}
func path(_ x:CGFloat,_ y:CGFloat)->CGMutablePath {
    let p=CGMutablePath();p.move(to:pt(x,y));return p
}
extension CGMutablePath {
    @discardableResult func curve(_ x1:CGFloat,_ y1:CGFloat,_ x2:CGFloat,_ y2:CGFloat,_ x:CGFloat,_ y:CGFloat)->Self{
        addCurve(to:pt(x,y),control1:pt(x1,y1),control2:pt(x2,y2));return self
    }
    @discardableResult func to(_ x:CGFloat,_ y:CGFloat)->Self { addLine(to:pt(x,y));return self }
    func end()->Self { closeSubpath();return self }
}
// Keep the 824 px macOS tile on the 1024 px canvas. A rounder silhouette
// makes IconServices shrink the entire scene onto a second, gray tile.
func iconFrame() -> CGPath {
    let a:CGFloat = 100, b:CGFloat = 924
    // Two cubics per corner share a 45° tangent at the diagonal.
    let r:CGFloat = 312, u:CGFloat = 192, t:CGFloat = 1.3, d:CGFloat = 62.7
    let v = 2*d-t
    let p=path(a+r,a).to(b-r,a)
    p.curve(b-u,a, b-v,a+t, b-d,a+d).curve(b-t,a+v, b,a+u, b,a+r).to(b,b-r)
    p.curve(b,b-u, b-t,b-v, b-d,b-d).curve(b-v,b-t, b-u,b, b-r,b).to(a+r,b)
    p.curve(a+u,b, a+v,b-t, a+d,b-d).curve(a+t,b-v, a,b-u, a,b-r).to(a,a+r)
    p.curve(a,a+u, a+t,a+v, a+d,a+d).curve(a+v,a+t, a+u,a, a+r,a).closeSubpath()
    return p
}
func star(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ ink:Int,_ tilt:CGFloat=0) {
    local {
        c.translateBy(x:x,y:y);c.rotate(by:tilt)
        glow(0,0,r*2.5,ink,0.32)
        let p=path(0,-r).curve(0.15*r,-0.26*r,0.2*r,-0.18*r,0.83*r,0)
        p.curve(0.2*r,0.16*r,0.15*r,0.26*r,0,r)
        p.curve(-0.15*r,0.26*r,-0.2*r,0.16*r,-0.83*r,0)
        p.curve(-0.2*r,-0.18*r,-0.15*r,-0.26*r,0,-r)
        fill(p,ink);stroke(p,2.4,ink)
    }
}
func backdrop() {
    let frame = iconFrame()
    local {
        c.setShadow(offset:CGSize(width:0,height:-13),blur:26,color:color(0x10092c,0.38))
        fill(frame,0x171342)
    }
    clipped(frame) {
        gradient(pt(430,98),pt(580,928),[color(0x111537),color(0x302875),color(0x8866d9),color(0xd889d0)])
        glow(684,482,497,0x5943ff,0.88)
        glow(330,572,432,0x69b9ff,0.81)
        glow(832,696,307,0xf998e6,0.82)
        glow(116,94,470,0x596dff,0.42)
        let light = path(78,514).curve(298,440,661,399,945,201).to(928,62).to(62,62).end()
        clipped(light) { gradient(pt(512,99),pt(515,518),[color(0xe5f0ff,0.11),color(0xc7aaff,0.01)]) }
        let stars:[(CGFloat,CGFloat,CGFloat)] = [(319,173,3.9),(348,209,3.2),(212,340,3.4),(150,446,3.8),(791,205,4.1),(854,310,3.2),(839,437,3.4),(717,153,3.3),(889,525,4.3),(169,302,3.2)]
        for (x,y,r) in stars {circle(x,y,r,0xfff6fc,0.74)}
        star(171,385,26,0xe5fcff,-0.16)
        star(813,259,22,0xffe79a,0.12)
        star(856,381,35,0xffebb7,0.12)
        star(745,172,15,0xc8d5ff,0.1)
        star(158,528,19,0xffe49a,-0.13)
        star(866,523,21,0xfff8d5,-0.13)
        // A small warm crescent above the eaves.
        glow(239,211,117,0xffc66d,0.54)
        let moon = path(256,173).curve(186,165,176,257,234,270)
            .curve(264,276,287,261,296,234)
            .curve(240,251,222,198,256,173).end()
        clipped(moon) {
            gradient(pt(229,168),pt(261,277),[color(0xfffce0),color(0xffd85e)])
        }
        stroke(moon,2.2,0xffec92)
        star(273,200,14,0xffee96,-0.12)
        // Laptop camera island recessed under the top edge.
        let island = path(334,94).curve(355,96,356,110,356,127)
            .curve(356,161,369,176,400,176).to(624,176)
            .curve(655,176,668,161,668,127).curve(668,110,669,96,690,94).end()
        local {
            c.setShadow(offset:CGSize(width:0,height:-7),blur:15,color:color(0x090329,0.45))
            fill(island,0x0b0a21)
        }
        stroke(island,3,0x7771bb,0.52)
        clipped(island) { gradient(pt(512,96),pt(512,176),[color(0x231f42),color(0x08091b)]) }
        circle(512,134,20,0x050515);circle(512,134,16,0x312b61)
        circle(512,134,12,0x0f1233);circle(510,131,6.8,0x6159cc)
        circle(508,129,3.3,0xafe3ff);circle(518,140,2,0x6e7ade)
        // Character is anchored by the center of the face, not the image box.
        local {
            let zoom:CGFloat=0.934
            let x=512-596*zoom
            let y:CGFloat=169
            let h=CGFloat(dragon.height)*zoom
            c.translateBy(x:x,y:y+h);c.scaleBy(x:zoom,y:-zoom)
            c.setShadow(offset:CGSize(width:0,height:-13),blur:21,color:color(0x22133f,0.43))
            c.draw(dragon,in:CGRect(x:0,y:0,width:dragon.width,height:dragon.height))
        }
        let sill = path(48,811).curve(318,783,705,783,976,811).to(976,955).to(48,955).end()
        local {
            c.setShadow(offset:CGSize(width:0,height:4),blur:12,color:color(0x281053,0.31))
            fill(sill,0x100c2a)
        }
        clipped(sill) {
            gradient(pt(512,784),pt(512,928),[color(0x635292),color(0x37295c),color(0x211840)])
            glow(494,817,328,0xa185fd,0.39)
            stroke(sill,34,0x9d93de,0.77)
            stroke(sill,10,0xe5eaff,0.76)
            let trim = path(423,846).to(601,846)
            stroke(trim,12,0x16132f,0.52)
            stroke(path(426,851).to(598,851),2.8,0xac9fea,0.46)
        }
        for sign:CGFloat in [-1,1] {
            local {
                c.translateBy(x:512+179*sign,y:792)
                c.scaleBy(x:sign,y:1)
                let hand=path(-47,3).curve(-44,-43,33,-52,46,-4)
                    .curve(53,23,42,42,24,40)
                    .curve(12,53,-4,50,-13,43)
                    .curve(-39,46,-55,30,-47,3).end()
                local {
                    c.setShadow(offset:CGSize(width:0,height:-9),blur:12,color:color(0x150729,0.53))
                    fill(hand,0xffebdf)
                }
                clipped(hand) { gradient(pt(0,-32),pt(0,48),[color(0xfff9ed),color(0xffe6de),color(0xffbaaf)]) }
                stroke(hand,5.7,0x633555)
                stroke(path(-14,42).curve(-17,37,-19,30,-17,20),4.3,0xb25b67)
                stroke(path(24,40).curve(27,35,27,29,24,18),4.3,0xb25b67)
                stroke(path(-25,-12).curve(-15,-21,-7,-20,-4,-20),5.2,0xfffefe,0.82)
            }
        }
    }
}
backdrop()
let master=c.makeImage()!
func save(_ side:Int,_ file:String) {
    let dst=context(side)
    dst.draw(master,in:CGRect(x:0,y:0,width:side,height:side))
    let target=CGImageDestinationCreateWithURL(directory.appendingPathComponent(file) as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(target,dst.makeImage()!,nil)
    precondition(CGImageDestinationFinalize(target))
}
save(1024,"AppIcon.png")
for side in [16,32,128,256,512] {
    save(side,"AppIcon.iconset/icon_\(side)x\(side).png")
    save(side*2,"AppIcon.iconset/icon_\(side)x\(side)@2x.png")
}

// Native PNG-compressed ICNS variants. Store @1x and @2x independently so
// Finder, Spotlight, the Dock, and alerts can select their exact display sizes.
let parts = [
    ("icp4","16x16"),("icp5","32x32"),("icp6","32x32@2x"),
    ("ic07","128x128"),("ic08","256x256"),("ic09","512x512"),("ic10","512x512@2x"),
    ("ic11","16x16@2x"),("ic12","32x32@2x"),("ic13","128x128@2x"),("ic14","256x256@2x")
]
func section(_ id:String,_ data:Data) -> Data {
    var result=Data(id.utf8)
    var size=UInt32(data.count+8).bigEndian
    withUnsafeBytes(of:&size) { result.append(contentsOf:$0) }
    result.append(data)
    return result
}
var items=Data(), toc=Data()
for (key,suffix) in parts {
    let image=try Data(contentsOf:directory.appendingPathComponent("AppIcon.iconset/icon_\(suffix).png"))
    let part=section(key,image)
    toc.append(part.prefix(8))
    items.append(part)
}
let container = section("icns",section("TOC ",toc)+items)
let url=directory.appendingPathComponent("AppIcon.icns")
try container.write(to:url,options:.atomic)
let verify=CGImageSourceCreateWithURL(url as CFURL,nil)!
let widths=(0..<CGImageSourceGetCount(verify)).map{ CGImageSourceCreateImageAtIndex(verify,$0,nil)!.width }
print("ICNS raster widths",widths)
precondition(Set([16,32,64,128,256,512,1024]).isSubset(of:Set(widths)))
