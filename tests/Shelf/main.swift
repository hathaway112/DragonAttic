import AppKit
// Resolve an existing directory before adding fixtures. On macOS the same
// temp folder can be returned as /private/var or /var by different APIs.
let workingDirectory = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
let root = workingDirectory.standardizedFileURL.appending(path:"build/ShelfFixtures/\(UUID())")
let index = root.appending(path:"meta/state.plist")
let a = root.appending(path:"口袋 零件.txt")
let b = root.appending(path:"📚-one.md")
let c = root.appending(path:"部件 #%-繁體.txt")
let d = root.appending(path:"测试目录")
let data = Data("test fixture".utf8)
try FileManager.default.createDirectory(at:d, withIntermediateDirectories:true)
for u in [a,b,c] { try data.write(to:u,options:.withoutOverwriting) }
let memory = FileShelf(store:nil)
precondition(memory.add([URL(string:"https://example.invalid/abc")!, URL(string:"file://unauthorized-server/test.txt")!]) == 0)
precondition(memory.urls.isEmpty)
let shelf = FileShelf(store:index)
var count = 0
shelf.changed = { count += 1 }
precondition(shelf.urls.isEmpty && !shelf.canUndo)
precondition(shelf.add([a,b,a]) == 2)
precondition(shelf.add([b]) == 0 && count == 1)
precondition(shelf.add([b.resolvingSymlinksInPath()]) == 0 && count == 1)
precondition(shelf.add([d,c]) == 2)
precondition(shelf.urls.map(\.path) == [d,c,a,b].map(\.path))
let reloaded = FileShelf(store:index)
precondition(reloaded.urls.map(\.path) == [d,c,a,b].map(\.path))
shelf.forget(a)
precondition(shelf.urls.map(\.path) == [d,c,b].map(\.path) && count == 3)
shelf.forget(a)
shelf.undo()
precondition(shelf.urls.map(\.path) == [d,c,a,b].map(\.path) && count == 4)
shelf.undo()
precondition(shelf.urls.map(\.path) == [a,b].map(\.path) && count == 5)
for u in [a,b,c] {let result = try Data(contentsOf:u); precondition(result == data)}
let moved = d.appending(path:"测试移动-1.txt")
try FileManager.default.moveItem(at:a,to:moved)
let movedShelf = FileShelf(store:index)
print("Bookmark tracked a fixture rename:",movedShelf.urls.first?.path == moved.path)
precondition(movedShelf.urls.first?.path == moved.path)
shelf.undo()
shelf.undo()
precondition(!shelf.canUndo && shelf.urls.isEmpty && count == 6)
precondition(FileShelf(store:index).urls.isEmpty)
print("PASSED • local files, non-file and host filtering, Unicode, directories, persistence, deduplication, undo, independent references, callback counts, original data")
if CommandLine.arguments.contains("--strip") {
    let frame = NSRect(x: 0, y: 0, width: 400, height: 68)
    let view = ShelfStrip(shelf: memory, frame: frame)
    memory.changed = {view.refresh()}
    memory.add([moved,b,c,d,index])
    view.layoutSubtreeIfNeeded()
    let viewport = view.subviews[0]
    let buttons = view.subviews.compactMap{$0 as? NSButton}
    precondition(buttons.count == 2)
    precondition(viewport.subviews.count == 5)
    precondition(!buttons[0].isEnabled && buttons[1].isEnabled)
    _ = buttons[1].target?.perform(buttons[1].action, with:buttons[1])
    precondition(buttons[0].isEnabled && !buttons[1].isEnabled)
    let visible = viewport.subviews.filter{!$0.isHidden}
    precondition(visible.count == 4)

    let bmp = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:800,pixelsHigh:136,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let graphics = NSGraphicsContext(bitmapImageRep:bmp)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let g = graphics.cgContext
    g.scaleBy(x:2,y:2)
    NSColor(calibratedRed:0.12,green:0.08,blue:0.19,alpha:1).setFill()
    frame.fill()
    func paint(_ view:NSView) {
        if view.isHidden {return}
        g.saveGState()
        g.translateBy(x:view.frame.minX,y:view.frame.minY)
        g.clip(to:view.bounds)
        if !view.subviews.isEmpty || view is NSButton { view.draw(view.bounds) }
        view.subviews.forEach(paint)
        g.restoreGState()
    }
    paint(view)
    NSGraphicsContext.restoreGraphicsState()
    try bmp.representation(using:.png,properties:[:])!.write(to:URL(filePath:"build/ShelfFixtures/preview.png"))
    let card = visible[0]
    let close = card.subviews[0] as! NSButton
    _ = close.target?.perform(close.action, with:close)
    precondition(memory.urls.count == 4 && memory.canUndo)
    memory.undo()
    precondition(memory.urls.count == 5)
    precondition(view.registeredDraggedTypes.isEmpty && viewport.subviews.allSatisfy{$0.registeredDraggedTypes.isEmpty})
    print("PASSED • layout, overflow arrows, remove click, undo, no drag destination")
}
