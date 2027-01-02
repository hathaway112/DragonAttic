#if INTEGRATION
import AppKit
import QuartzCore

extension Companion {
    private func checkGeometry(_ verify:(Bool,String)->Void) {
        let displays=[
            Anchor(middle:735,edge:924,width:179,band:32,scale:2),
            Anchor(middle:-865,edge:740,width:212,band:37,scale:2),
            Anchor(middle:2038.5,edge:-34,width:181,band:33,scale:2),
            Anchor(middle:1031,edge:901,width:174,band:0,scale:1),
            Anchor(middle:987.5,edge:920.5,width:174,band:0,scale:2)]
        for d in displays {
            let transitions:[(Shape,Shape)]=[(.tucked,.peek),(.peek,.tucked),(.tiny,.peek),(.peek,.room),(.room,.tucked),(.room,.tiny)]
            for (a,b) in transitions {
                let m=IslandMotion(from:d.pose(a),to:d.pose(b),start:0,animated:true)
                let frame=d.rect(a).union(d.rect(b))
                var last=m.from
                for i in 0...96 {
                    let p=m.value(at:Double(i)/96*m.duration)
                    let path=d.outline(p,in:frame)
                    let origin=CGPoint(x:d.middle-frame.minX,y:d.edge-frame.minY)
                    let limit=CGRect(origin:.zero,size:frame.size).insetBy(dx:-0.01,dy:-0.01)
                    let ordered=(p.span-last.span)*(m.to.span-m.from.span) >= -0.00001
                    guard ordered && limit.contains(path.boundingBoxOfPath) &&
                          path.contains(CGPoint(x:origin.x,y:origin.y-p.depth/2)) else {
                        verify(false,"\(a) to \(b) continuity at \(i) on \(d)");return
                    }
                    if d.hasCutout {
                        for sign:CGFloat in [-1,1] {
                            let x=origin.x+sign*(d.width/2-1)
                            guard path.contains(CGPoint(x:x,y:origin.y+1)) && path.contains(CGPoint(x:x,y:origin.y-0.5)) &&
                                  !path.contains(CGPoint(x:origin.x+sign*(p.crown/2+1),y:origin.y+2)) else {
                                verify(false,"bezel coverage \(a) to \(b) at \(i) on \(d)");return
                            }
                        }
                    }
                    last=p
                }
                let immediate=IslandMotion(from:m.from,to:m.to,start:0,animated:false)
                guard immediate.value(at:0).span==m.to.span else {verify(false,"reduce motion");return}
            }
        }
        verify(true,"2,910 transition samples across Retina, external and offset displays, plus reduced motion")
    }
    func checkApp() {
        // A relative NSURL can write successfully to an NSPasteboard without
        // offering public.file-url. Finder supplies an absolute URL on a drag.
        let dir=URL(fileURLWithPath:ProcessInfo.processInfo.environment["DRAGON_TEST_DIR"] ?? "build/Validation",isDirectory:true).absoluteURL
        try! FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        func info(_ str:String) { print(str);fflush(stdout) }
        func verify(_ condition:Bool,_ str:String) {
            if !condition {info("FAILED "+str);exit(5)}
            info("OK "+str)
        }
        func finish() {
            if let m=artView.motion {
                model.clock=max(model.clock,m.start+m.duration+0.001)
                settleMotion()
            }
        }
        func draw(_ name:String) {
            finish()
            artView.refreshShelf()
            artView.needsDisplay=true;artView.layoutSubtreeIfNeeded();artView.displayIfNeeded()
            let region=anchor.rect(model.shape).offsetBy(dx:-main.frame.minX,dy:-main.frame.minY)
            let pic=artView.bitmapImageRepForCachingDisplay(in:region)!
            artView.cacheDisplay(in:region,to:pic)
            try! pic.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(name+".png"))
        }
        func click(_ p:CGPoint,_ flags:NSEvent.ModifierFlags=[]) {
            func event(_ type:NSEvent.EventType)->NSEvent {
                NSEvent.mouseEvent(with:type,location:p,modifierFlags:flags,timestamp:0,windowNumber:main.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            }
            main.sendEvent(event(.leftMouseDown)); main.sendEvent(event(.leftMouseUp))
        }
        let h=model
        let live=signals.read()
        info("Physical anchor \(anchor.hardware), scale \(anchor.scale), main \(main.frame), live \(live)")
        verify(main.isVisible && !main.canBecomeKey && !main.canBecomeMain,"single nonactivating panel")
        verify(main.frame==anchor.surface,"tucked geometry")
        verify(!main.ignoresMouseEvents && main.level.rawValue>NSWindow.Level.statusBar.rawValue,"above active windows")
        func hit(_ x:CGFloat,_ y:CGFloat)->Bool {
            let q=CGPoint(x:anchor.middle+x,y:anchor.edge+y)
            return NSWindow.windowNumber(at:q,belowWindowWithWindowNumber:0)==main.windowNumber
        }
        func flushPanel() {
            main.displayIfNeeded()
            CATransaction.flush()
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.05))
        }
        func checkEdges(_ state:Shape) {
            let pose=anchor.pose(state), frame=main.frame
            let visual=anchor.bounds(pose)
            verify(frame==anchor.surface && frame.contains(visual) && visual.midX==anchor.middle && visual.maxY==anchor.top,"\(state) centered at bezel")
            let body=main.convertPoint(fromScreen:CGPoint(x:anchor.middle,y:anchor.edge-pose.depth/2))
            let below=main.convertPoint(fromScreen:CGPoint(x:anchor.middle,y:anchor.edge-pose.depth-5))
            verify(artView.hitTest(body) != nil && artView.hitTest(below) == nil,"\(state) local hit region follows the outline")
            // WindowServer publishes the new alpha mask asynchronously. The
            // old and new shapes can both cover the center. Probe both sides
            // of the new lower edge before testing the rest of the mask.
            flushPanel()
            let deadline=CACurrentMediaTime()+0.45
            func edgeIsCurrent()->Bool {hit(0,3-pose.depth) && !hit(0,-pose.depth-5)}
            while !edgeIsCurrent() && CACurrentMediaTime()<deadline {
                RunLoop.current.run(until:Date(timeIntervalSinceNow:0.01))
            }
            verify(edgeIsCurrent(),"\(state) WindowServer has the current lower edge")
            verify(!hit(0,-pose.depth-5),"\(state) clicks pass below")
            verify(hit(0,-pose.depth/2),"\(state) receives body input")
            guard anchor.hasCutout else {return}
            for sign:CGFloat in [-1,1] {
                let inner=sign*(pose.crown/2-3),outer=sign*(pose.crown/2+3)
                verify(hit(inner,anchor.band/2) && !hit(outer,anchor.band/2),"\(state) window ends at crown on side \(Int(sign))")
                if state == .tucked || state == .peek {
                    verify(hit(inner,-3) && !hit(outer,-3),"\(state) vertical alignment at ledge")
                    verify(!hit(inner,-pose.depth+2),"\(state) corner passes clicks")
                }
                if state == .room {
                    verify(!hit(sign*160,anchor.band/2) && hit(sign*160,-54),"room leaves menu extras free")
                }
            }
        }
        checkEdges(.tucked)
        let compact=anchor.bounds(anchor.pose(.tucked))
        verify(compact.minX==anchor.hardware.minX && compact.maxX==anchor.hardware.maxX,"compact sides match both physical edges")
        let peek=anchor.bounds(anchor.pose(.peek))
        verify(peek.minX<compact.minX && (compact.minX-peek.minX)==(peek.maxX-compact.maxX),"equal expansion on both sides")
        checkGeometry(verify)
        h.clock=14;draw("Tucked");verify(h.face == .nap,"sleeping magician")
        h.clock=33;draw("Awake");verify(h.face == .peek,"spontaneous peek")
        h.reading=HouseReading(battery:90,charging:false,night:false,music:true,player:"Apple Music",bpm:nil)
        draw("TuckedMusic")
        show(.peek);draw("Hover")
        checkEdges(.peek)
        verify(h.compactLines.1=="Apple Music · 轻轻摇摆","music preview")
        let expansion=anchor.pose(.peek)
        let available=expansion.span-AtticArt.previewLead-AtticArt.previewTail
        let needed=(h.compactLines.1 as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:AtticArt.subtitleSize,weight:.medium)]).width
        info("Apple Music line needs \(needed) pt, available \(available) pt")
        verify(needed<=available,"untruncated Apple Music label")
        click(CGPoint(x:anchor.middle-main.frame.minX,y:anchor.edge-main.frame.minY-34))
        verify(h.shape == .room && main.frame == anchor.surface,"AppKit click opens room")
        h.clock+=0.44;draw("Room");checkEdges(.room)
        click(CGPoint(x:231,y:230))
        verify(h.activity == .pat && h.waveID==1 && h.fullBody,"pet animation has priority over player output")
        h.clock+=0.45;draw("Pet")
        click(CGPoint(x:74,y:263))
        verify(h.activity == .stars,"moon wish")
        click(CGPoint(x:388,y:147))
        verify(h.sleeping,"lamp")
        h.clock+=0.38;draw("Doze")
        click(CGPoint(x:388,y:147))
        verify(!h.sleeping,"lamp wakes")
        click(CGPoint(x:167,y:99));verify(h.audioTab,"music tab")
        draw("Audio");click(CGPoint(x:311,y:47));h.clock+=0.5;click(CGPoint(x:311,y:47))
        verify(h.manual && h.tappedBPM==120 && h.face == .headset,"tap tempo")
        draw("BPM");click(CGPoint(x:398,y:46))
        verify(!h.manual,"manual stop")
        click(CGPoint(x:40,y:98));verify(!h.audioTab,"back to files")
        click(CGPoint(x:367,y:364));verify(h.pinned,"pin")
        click(CGPoint(x:440,y:364));verify(h.shape == .tucked && !h.pinned,"fold")
        finish();h.reading=HouseReading(battery:90,charging:false,night:false,music:false,player:nil,bpm:nil)
        let board=NSPasteboard.withUniqueName()
        let sample=dir.appendingPathComponent("星星的来信.txt")
        let original=Data("来自阁楼的晚安。".utf8)
        try! original.write(to:sample)
        verify(board.writeObjects([sample as NSURL]),"isolated drag pasteboard")
        verify(board.types?.contains(.fileURL) == true,"drag fixture offers a file URL")
        onDrag();draw("Drag")
        verify(h.dragging && h.shape == .peek,"drag hover")
        verify(take(board),"accept local file URL")
        draw("Grab")
        verify(h.shelf.urls.count==1 && h.face == .files,"file reception")
        verify(take(board) && h.shelf.urls.count==1,"deduplication")
        board.releaseGlobally()
        enter();h.clock+=0.51;draw("Shelf")
        verify(!artView.shelfView.isHidden && artView.shelfView.superview===artView,"visible shelf")
        let sub=artView.hitTest(CGPoint(x:49,y:32))
        verify(sub != nil && sub !== artView,"file card hit-test")
        h.shelf.forget(sample)
        verify(h.shelf.urls.isEmpty,"forget")
        draw("AfterForget");click(CGPoint(x:392,y:101))
        verify(h.shelf.urls.count==1 && (try? Data(contentsOf:sample))==original,"undo and original integrity")
        fold();h.small=true;fold();draw("Tiny")
        checkEdges(.tiny)
        verify(anchor.bounds(anchor.pose(.tiny)).height==anchor.band+8,"8pt small mode")
        h.small=false;h.readyForAlerts=true
        h.process(HouseReading(battery:19,charging:false,night:false,music:false,player:nil,bpm:nil))
        verify(h.alertPending == .charger && h.face == .plug,"low battery")
        h.alertPending=nil
        h.process(HouseReading(battery:19,charging:true,night:true,music:false,player:nil,bpm:nil))
        verify(h.alertPending == .late && !h.low,"charging and bedtime")
        h.alertPending=nil
        h.announce(.late,"夜深啦，今天就到这里好不好？",6)
        show(.peek,animated:false);draw("Bedtime")
        h.clock+=7;h.process(HouseReading(battery:90,charging:true,night:false,music:true,player:"网易云音乐",bpm:nil))
        verify(h.music && h.face == .headset,"music signal")
        h.autoMusic=false
        verify(!h.music,"music opt-out")
        verify(optionsMenu().items.count>7,"menu commands")
        verify(optionsMenu().items.contains(where:{$0.tag==10 && $0.title=="去跑酷"}),"parkour menu")
        verify(!h.autoParkour,"automatic runs default off")
        checkRunningRoutes(verify)
        h.small=false;h.until = -1;h.autoMusic=true
        enter();draw("ReadyToRun")
        click(CGPoint(x:180,y:363))
        verify(h.outing == .departing && h.shape == .tiny,"room button launches parkour")
        finish();updateParkour(false)
        guard let actor=runner else {verify(false,"runner ready");return}
        let overlay=actor.panel
        verify(overlay.isVisible && overlay.ignoresMouseEvents && !overlay.canBecomeKey && !overlay.canBecomeMain,"nonactivating click-through runner")
        for i in 1...159 {
            h.clock+=1.0/60;updateParkour(false)
            if i==84 {
                flushPanel()
                let pt=actor.trip.pose.foot
                let target=NSWindow.windowNumber(at:CGPoint(x:pt.x,y:pt.y+35),belowWindowWithWindowNumber:0)
                verify(target != overlay.windowNumber,"WindowServer passes clicks through runner")
                let canvas=overlay.contentView!
                guard let root=canvas.layer,let sprite=root.sublayers?.first else {verify(false,"missing sprite layer");return}
                let global=CGPoint(x:overlay.frame.minX+sprite.frame.minX+119,y:overlay.frame.minY+sprite.frame.minY+111)
                verify(hypot(global.x-pt.x,global.y-pt.y)<0.8 && sprite.animationKeys()==nil,"frame and atlas move together without implicit lag")
                verify(!canvas.isFlipped && !root.isGeometryFlipped && root.sublayers?.count==1 && sprite.contents != nil,
                       "single upright, nonempty sprite layer")
                let pic=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:476,pixelsHigh:468,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:32)!
                let g=NSGraphicsContext(bitmapImageRep:pic)!.cgContext
                g.scaleBy(x:2,y:2)
                g.translateBy(x:-sprite.frame.minX,y:-sprite.frame.minY)
                root.render(in:g)
                try! pic.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent("Climb.png"))
                verify(pic.colorAt(x:pic.pixelsWide/2,y:pic.pixelsHigh/3)!.alphaComponent>0.5,"visible overlay has a solid character")
            }
        }
        verify(actor.trip.age>2.5 && actor.trip.rail != nil,"routed to an actual ledge or desktop fallback")
        tuckedLock=false;updateParkour(true);draw("Recall")
        verify(h.shape == .tucked && h.away,"hover offers recall")
        click(CGPoint(x:anchor.middle-main.frame.minX,y:anchor.edge-main.frame.minY-14))
        verify(h.returning && actor.trip.returning,"click recalls dragon")
        finish()
        for _ in 0...185 where h.away {h.clock+=1.0/60;updateParkour(false)}
        finish()
        verify(!h.away && !overlay.isVisible && runner==nil && h.shape == .tucked,"back home and overlay removed")
        click(CGPoint(x:anchor.middle-main.frame.minX,y:anchor.edge-main.frame.minY-14),.option)
        verify(h.outing == .departing,"Option-click starts another trip")
        finish();updateParkour(false);onDrag();finish()
        verify(!h.away && h.dragging && runner==nil && h.shape == .peek,"file drag takes priority over parkour")
        h.dragging=false;fold();finish()
        // Inject positions into our own display tick. Keep the user's cursor
        // and real mouse events completely independent of this test.
        guard let physics=optionsMenu().item(withTag:14),
              let mischief=optionsMenu().item(withTag:15),
              let chase=optionsMenu().item(withTag:13) else {verify(false,"play controls");return}
        verify(physics.state == .on && mischief.state == .on && chase.isEnabled,"desktop interaction defaults and menu actions")
        option(physics);option(mischief)
        verify(!h.windowPhysics && !h.cursorPranks,"play settings can be disabled independently of the running schedule")
        enter();h.hovered = .chase;draw("ChaseReady")
        click(CGPoint(x:233,y:363))
        verify(huntRequested && h.outing == .departing,"manual chase is available without spontaneous pounces")
        finish()
        let target=CGPoint(x:anchor.middle+46,y:anchor.edge-272)
        func samplePointerTick(_ dx:CGFloat=0,down:Bool=false) {
            h.clock+=1.0/60
            updateParkour(false,pointer:CGPoint(x:target.x+dx,y:target.y),pressed:down)
        }
        samplePointerTick()
        guard let chaser=runner else {verify(false,"chaser ready");return}
        verify(!chaser.trip.physicsEnabled && !chaser.trip.canMeetCursor,"settings applied at launch")
        for _ in 0..<158 where chaser.trip.phase != .cling {samplePointerTick()}
        for _ in 0..<15 {samplePointerTick()}
        flushPanel()
        verify(chaser.trip.phase == .cling && chaser.trip.pose.cursor==target && chaser.trip.pose.cue == .caught,
               "room button, pounce and animated grasp")
        let hitNumber=NSWindow.windowNumber(at:target,belowWindowWithWindowNumber:0)
        verify(chaser.panel.ignoresMouseEvents && !chaser.panel.canBecomeKey && hitNumber != chaser.panel.windowNumber,
               "grasp leaves real click target accessible through the overlay")
        for dx:CGFloat in [18,36,54,72,90,72,54,36,18,0] {samplePointerTick(dx)}
        verify(chaser.trip.phase == .thrown && chaser.trip.pose.cursor==nil,"throw and let go after reversal")
        for _ in 0..<455 where h.away {samplePointerTick()}
        finish()
        verify(!h.away && !chaser.panel.isVisible && runner==nil,"throw lands and returns home without leaving a window")
        option(physics);option(mischief)
        click(CGPoint(x:anchor.middle-main.frame.minX,y:anchor.edge-main.frame.minY-14),.shift)
        verify(huntRequested && h.outing == .departing,"Shift-click brings dragon to cursor")
        finish()
        for _ in 0..<125 {samplePointerTick()}
        verify(runner?.trip.phase == .cling,"Shift-click uses the same chase")
        samplePointerTick(down:true)
        verify(runner?.trip.phase == .fall && runner?.trip.pose.cursor==nil,"mouse press releases immediately")
        onDrag();finish()
        verify(!h.away && h.dragging && runner==nil && h.shape == .peek,"dragged files have priority during cursor play")
        h.dragging=false;fold();finish()
        option(chase);finish();samplePointerTick()
        verify(runner?.trip.hunt==true,"menu launches chase")
        requestReturn()
        for _ in 0...190 where h.away {samplePointerTick()}
        finish()
        verify(!h.away && runner==nil && h.cursorPranks && h.windowPhysics,"cancel during descent clears the game")
        h.small=true;beginParkour();finish();updateParkour(false)
        stopForSpaceChange(Notification(name:NSWorkspace.activeSpaceDidChangeNotification))
        finish()
        verify(runner==nil && !h.away && h.shape == .tiny,"space change restores minimal mode")
        // Reminders can be queued while the sprite is away. Their facts
        // must still hold on arrival.
        let power=Home(prefs:nil,store:nil)
        power.clock=30;power.outing = .running
        power.process(HouseReading(battery:12,charging:false,night:false,music:false,player:nil,bpm:nil))
        verify(power.alertPending == .charger,"queued low charge during trip")
        power.process(HouseReading(battery:13,charging:true,night:false,music:false,player:nil,bpm:nil))
        verify(power.alertPending==nil,"connecting power cancels queued warning")
        power.process(HouseReading(battery:55,charging:false,night:true,music:false,player:nil,bpm:nil))
        verify(power.alertPending == .late,"late reminder queued")
        power.process(HouseReading(battery:55,charging:false,night:false,music:false,player:nil,bpm:nil))
        verify(power.alertPending==nil,"daybreak cancels queued late warning")
        let clock=Home(prefs:nil,store:nil)
        func cadence(_ busy:Bool=false,_ travel:Bool=false,_ saving:Bool=false)->Double {
            MotionClock.rate(home:clock,transition:busy,travelling:travel,maximum:120,saving:saving)
        }
        verify(cadence()<=15,"rest mode retains low refresh")
        verify(cadence(true)==120 && cadence(false,true)==120,"transitions and running respect 120 Hz maximum")
        clock.reading=HouseReading(battery:40,charging:true,night:false,music:true,player:"Apple Music",bpm:nil)
        verify(cadence()==60,"music uses 60 Hz")
        verify(cadence(false,true,true)==30 && cadence(true,false,true)==30,"power saver limits active refresh")
        verify(MotionClock.frameTime(101.016,observed:101,origin:100,previous:1.02)==1.02 &&
               MotionClock.frameTime(.nan,observed:102,origin:100,previous:1.02)==2,"frame time monotonic with invalid or late callbacks")
        let leaps=(0...202).map{AtticArt.leap(at:Double($0)/120)?.height ?? 0}
        verify(leaps.max()!>28 && leaps.min()! == 0 && leaps.last! == 0 &&
               zip(leaps,leaps.dropFirst()).allSatisfy{abs($0-$1)<1.65},"continuous two-hop arc with grounded endpoints")
        verify(optionsMenu().items.contains{$0.tag==12 && $0.title=="登录时自动启动"},"login item appears in menu without changing machine settings")
        let descriptor=NSAppleEventDescriptor(eventClass:AEEventClass(kCoreEventClass),eventID:AEEventID(kAEOpenApplication),
            targetDescriptor:nil,returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
        verify(!LoginItem.loginEvent(descriptor),"manual opening stays normal")
        descriptor.setParam(NSAppleEventDescriptor(enumCode:OSType(keyAELaunchedAsLogInItem)),forKeyword:AEKeyword(keyAEPropData))
        verify(LoginItem.loginEvent(descriptor),"login launch selects quiet path")
        h.small=false;fold();finish();beginParkour();finish();updateParkour(false)
        stopForSpaceChange(Notification(name:NSWorkspace.screensDidSleepNotification))
        verify(suspended && runner==nil && !main.isVisible && h.shape == .tucked,"screen sleep stops drawing and releases runner")
        stopForSpaceChange(Notification(name:NSWorkspace.sessionDidResignActiveNotification))
        stopForSpaceChange(Notification(name:NSWorkspace.screensDidWakeNotification))
        verify(suspended && !main.isVisible,"session lock holds a second independent pause")
        stopForSpaceChange(Notification(name:NSWorkspace.sessionDidBecomeActiveNotification))
        verify(!suspended && main.isVisible && runner==nil && !h.away,"unlock restores one compact panel")
        invisible=true;main.orderOut(nil)
        stopForSpaceChange(Notification(name:NSWorkspace.willSleepNotification))
        stopForSpaceChange(Notification(name:NSWorkspace.didWakeNotification))
        verify(!main.isVisible && invisible && !suspended,"temporary hide survives sleep")
        invisible=false;showingHelp=true
        applicationDidChangeScreenParameters(Notification(name:NSApplication.didChangeScreenParametersNotification))
        reopen();beginParkour()
        verify(!main.isVisible && !h.away,"no panel or trip under help or file picker")
        showingHelp=false;show(.tucked,animated:false)
        h.small=true;fold();finish()
        for _ in 0..<3 {
            beginParkour();finish();updateParkour(false);requestReturn()
            h.clock+=0.2;updateParkour(false);finish()
            guard runner==nil && !h.away && h.shape == .tiny else {verify(false,"cancelled trip state leak");return}
        }
        verify(true,"repeated starts and immediate recalls release all overlays")
        info("INTEGRATION PASSED")
        NSApp.terminate(nil)
    }
}
#endif
