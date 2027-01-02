import AppKit
import QuartzCore
import UniformTypeIdentifiers

final class FloatingPanel:NSPanel {
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect {frameRect}
    init(_ r:NSRect,_ name:String) {
        super.init(contentRect:r,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        self.title=name
        self.backgroundColor = .clear
        self.isOpaque=false
        self.hasShadow=false
        self.hidesOnDeactivate=false
        self.isReleasedWhenClosed=false
        self.isMovable=false
        self.isExcludedFromWindowsMenu=true
        self.acceptsMouseMovedEvents=true
        self.isRestorable=false
        self.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        self.level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+2)
    }
}

class Receiver:NSView {
    weak var host:Companion?
    init(_ host:Companion) {
        self.host=host
        super.init(frame:.zero)
        wantsLayer=true
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("白龙小屋，点开或拖入文件暂存")
    }
    required init?(coder:NSCoder) {fatalError()}
    override func acceptsFirstMouse(for e:NSEvent?)->Bool {true}
    override var mouseDownCanMoveWindow:Bool {false}
    override func accessibilityPerformPress()->Bool {host?.toggle();return true}
    override func mouseDown(with e:NSEvent) {host?.toggle()}
    override func rightMouseDown(with e:NSEvent) {host?.preferences(e,self)}
    private func allowed(_ s:NSDraggingInfo)->Bool {
        if s.draggingSource != nil {return false}
        return s.draggingSourceOperationMask.contains(.copy) && s.draggingPasteboard.canReadObject(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true])
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {
        guard allowed(sender) else {return []}
        host?.onDrag();return .copy
    }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation {
        if host?.model.dragging == true {host?.lastDrag=host?.model.clock ?? 0;return .copy}
        return draggingEntered(sender)
    }
    override func draggingExited(_ sender:NSDraggingInfo?) { host?.dragLeft() }
    override func prepareForDragOperation(_ sender:NSDraggingInfo)->Bool {allowed(sender)}
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        guard allowed(sender) else {host?.dragLeft();return false}
        return host?.take(sender.draggingPasteboard) ?? false
    }
    override func draggingEnded(_ sender:NSDraggingInfo) { host?.dragLeft() }
}

final class AtticView:Receiver {
    let shelfView:ShelfStrip
    var pointerArea:NSTrackingArea?
    var down:Place?
    var isHit=false
    var motion:IslandMotion?
    var isAnimating:Bool {motion != nil}
    private var previousInk=CGRect.null
    func redrawInk() {
        guard let host,let panel=window else {needsDisplay=true;return}
        let rect=host.anchor.bounds(presentation(at:host.model.clock))
            .offsetBy(dx:-panel.frame.minX,dy:-panel.frame.minY)
        let damage=rect.union(previousInk).insetBy(dx:-1,dy:-1).integral
        previousInk=rect
        setNeedsDisplay(damage.intersection(bounds))
    }
    override func hitTest(_ point:NSPoint) -> NSView? {
        guard let host, let panel=window, let a=host.anchor else {return nil}
        let p=convert(point,from:superview)
        guard a.outline(presentation(at:host.model.clock),in:panel.frame).contains(p) else {return nil}
        return super.hitTest(point)
    }
    func presentation(at time:Double)->IslandPose {
        if let motion {return motion.value(at:time)}
        return host!.anchor.pose(host!.model.shape)
    }
    override init(_ owner:Companion) {
        shelfView=ShelfStrip(shelf:owner.model.shelf,frame:AtticArt.shelfRect)
        super.init(owner)
        shelfView.isHidden=true
        addSubview(shelfView)
        clipsToBounds=true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }
    required init?(coder:NSCoder) {fatalError()}
    var roomOffset:NSPoint {
        guard let host,let a=host.anchor, let w=window else {return .zero}
        let box=a.bounds(a.pose(.room))
        return NSPoint(x:box.minX-w.frame.minX,y:box.minY-w.frame.minY)
    }
    func roomPoint(_ e:NSEvent)->NSPoint {
        let p=convert(e.locationInWindow,from:nil),offset=roomOffset
        return NSPoint(x:p.x-offset.x,y:p.y-offset.y)
    }
    func refreshShelf() {
        guard let h=host?.model else {return}
        let hidden=h.shape != .room || h.audioTab || h.shelf.isEmpty || h.dragging || isAnimating
        if !hidden {
            let offset=roomOffset
            let f=AtticArt.shelfRect.offsetBy(dx:offset.x,dy:offset.y)
            if f != shelfView.frame {shelfView.frame=f}
        }
        if hidden != shelfView.isHidden {shelfView.isHidden=hidden}
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let host,let panel=window,let c=NSGraphicsContext.current?.cgContext else {return}
        c.clear(dirtyRect)
        host.art.render(host.model,in:c,anchor:host.anchor,frame:panel.frame,pose:presentation(at:host.model.clock))
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerArea { removeTrackingArea(pointerArea) }
        let a=NSTrackingArea(rect:.zero,options:[.inVisibleRect,.activeAlways,.mouseEnteredAndExited,.mouseMoved,.cursorUpdate],owner:self,userInfo:nil)
        pointerArea=a;addTrackingArea(a)
    }
    override func cursorUpdate(with event:NSEvent) {mouseMoved(with:event)}
    override func mouseExited(with event:NSEvent) {host?.model.hovered=nil;NSCursor.arrow.set()}
    override func mouseMoved(with event:NSEvent) {
        guard let host else {return}
        let p=roomPoint(event)
        let hit=host.model.shape == .room && !isAnimating ? host.art.hit(p):nil
        if let hit,hit.action != host.model.hovered {toolTip=hit.help}
        if hit == nil && host.model.hovered != nil {toolTip=nil}
        host.model.hovered=hit?.action
        if hit != nil || host.model.shape != .room || p.y>=386 {NSCursor.pointingHand.set()} else {NSCursor.arrow.set()}
    }
    override func mouseDown(with e:NSEvent) {
        guard let host else {return}
        if e.modifierFlags.contains(.control) {host.preferences(e,self);return}
        if host.model.away {host.requestReturn();return}
        if e.modifierFlags.contains(.shift) {host.beginParkour(hunt:true);return}
        if e.modifierFlags.contains(.option) {host.beginParkour();return}
        if host.model.shape != .room {host.enter();return}
        let p=roomPoint(e)
        if p.y>=386 {host.fold();return}
        guard !isAnimating else {return}
        down=host.art.hit(p)?.action
        isHit=true
    }
    override func mouseUp(with e:NSEvent) {
        defer {isHit=false;down=nil}
        guard let host,host.model.shape == .room,isHit else {return}
        if let action=host.art.hit(roomPoint(e))?.action,action==down {host.perform(action,event:e)}
    }
}

final class Companion:NSObject,NSApplicationDelegate {
    #if INTEGRATION
    let test=CommandLine.arguments.contains("--integration")
    #else
    let test=false
    #endif
    lazy var resources=Bundle.main.resourceURL!
    lazy var art=AtticArt(resources:resources)
    lazy var model:Home = {
        let support=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first!
        return Home(prefs:test ? nil:UserDefaults.standard,store:test ? nil:support.appendingPathComponent("local.mafty.DragonAttic/Shelf.plist"))
    }()
    var status:NSStatusItem!
    var main:FloatingPanel!
    var anchor:Anchor!
    lazy var artView=AtticView(self)
    let signals=HouseSignals()
    let queue=DispatchQueue(label:"DragonAttic.Signals",qos:.utility)
    var checking=false
    var timer:Timer?
    private var frameLink:CADisplayLink?
    private var displayDriven=false
    var pauses=Set<Notification.Name>()
    var suspended:Bool {!pauses.isEmpty}
    var panelHiddenForDialog:Bool {chooser != nil || showingHelp}
    var showingHelp=false
    var lastPoll:Double = -3
    var lastDraw:Double = -1
    var lastDrag:Double=0
    var exitedAt:Double?
    var hideAfter=0.0
    var nextHover=0.0
    var tuckedLock=false
    var invisible=false
    var ready=false
    var currentHz=0.0
    var animationFPS=60.0
    var visitor:Double?
    var chooser:NSOpenPanel?
    var runner:RunningCompanion?
    var outingIndex=0
    var nextOuting=240.0
    var invitation=CursorInvitation()
    var huntRequested=false
    var automaticOuting=false
    func applicationDidFinishLaunching(_ n:Notification) {
        if !test {
            let other=NSRunningApplication.runningApplications(withBundleIdentifier:Bundle.main.bundleIdentifier ?? "").first{ $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if other != nil {
                DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.mafty.DragonAttic.show"),object:nil,userInfo:nil,deliverImmediately:true)
                NSApp.terminate(nil);return
            }
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(reopen),name:Notification.Name("local.mafty.DragonAttic.show"),object:nil)
        }
        let quiet=LoginItem.startQuietly
        art.prepareRoom(model)
        art.prepareRunner()
        createStatus()
        attach(to:display(),quiet:quiet)
    }
    private func attach(to screen:NSScreen?,quiet:Bool) {
        // Login can precede the first usable screen (for example, a dock
        // waking up). Keep this instance, without making a second status item.
        guard !ready else {return}
        guard let display=screen else {
            DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in
                guard let self else {return}
                self.attach(to:self.display(),quiet:quiet)
            }
            return
        }
        model.origin=ProcessInfo.processInfo.systemUptime
        anchor=Anchor(display)
        animationFPS=Double(min(120,max(60,display.maximumFramesPerSecond)))
        main=FloatingPanel(anchor.surface,"白龙小屋")
        main.contentView=artView
        model.shelf.changed={ [weak self] in
            guard let self else {return}
            self.artView.shelfView.refresh()
            self.artView.refreshShelf()
            self.artView.needsDisplay=true
        }
        let center=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.willSleepNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self,selector:#selector(stopForSpaceChange(_:)),name:name,object:nil)
        }
        ready=true
        main.orderFrontRegardless()
        if test {
            model.readyForAlerts=false
            show(.tucked,animated:false)
            #if INTEGRATION
            DispatchQueue.main.asyncAfter(deadline:.now()+0.22) { [weak self] in self?.checkApp() }
            #endif
        } else if quiet {
            show(model.small ? .tiny:.tucked,animated:false)
            update()
        } else if CommandLine.arguments.contains("--parkour") {
            beginParkour()
            update()
        } else {
            enter()
            hideAfter=9
            model.announce(.hello,"进来坐坐呀，点点本龙的头！",5)
            update()
        }
    }
    func display()->NSScreen? {
        NSScreen.screens.first(where:{$0.safeAreaInsets.top>0 && $0.auxiliaryTopLeftArea != nil}) ?? NSScreen.main ?? NSScreen.screens.first
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) {
        guard ready else {return}
        if model.away {cancelParkour();model.shape=model.small ? .tiny:.tucked}
        resetFrameClock()
        guard let display=display() else {
            pauses.insert(NSApplication.didChangeScreenParametersNotification)
            main.orderOut(nil);return
        }
        pauses.remove(NSApplication.didChangeScreenParametersNotification)
        anchor=Anchor(display)
        animationFPS=Double(min(120,max(60,display.maximumFramesPerSecond)))
        show(model.shape,animated:false)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        reopen();return false
    }
    @objc func reopen() {
        if ready && !suspended && !panelHiddenForDialog {enter()}
    }
    func applicationWillTerminate(_ notification:Notification) {
        ready=false;resetFrameClock()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        cancelParkour()
        model.clearMusic()
        if let status {NSStatusBar.system.removeStatusItem(status)}
        DistributedNotificationCenter.default().removeObserver(self)
    }

    func resetFrameClock() {
        timer?.invalidate();timer=nil
        frameLink?.invalidate();frameLink=nil
        currentHz=0;displayDriven=false
    }
    @objc private func displayFrame(_ sender:CADisplayLink) {
        guard sender===frameLink,displayDriven else {return}
        update(presentation:sender.targetTimestamp)
    }
    func setFPS(_ rate:Double) {
        guard !test,ready,!suspended else {return}
        let synced=rate>=30 && main.isVisible && !panelHiddenForDialog && !invisible
        if currentHz==rate && synced==displayDriven {return}
        currentHz=rate;displayDriven=synced
        timer?.invalidate();timer=nil
        if synced {
            let link:CADisplayLink
            if let existing=frameLink {link=existing}
            else {
                link=artView.displayLink(target:self,selector:#selector(displayFrame(_:)))
                link.add(to:.main,forMode:.common)
                frameLink=link
            }
            link.preferredFrameRateRange=CAFrameRateRange(minimum:30,maximum:Float(rate),preferred:Float(rate))
            link.isPaused=false
            return
        }
        frameLink?.isPaused=true
        let t=Timer(timeInterval:1/rate,repeats:true){[weak self]_ in self?.update()}
        t.tolerance=0.05/rate
        RunLoop.main.add(t,forMode:.common)
        timer=t
    }
    func update(presentation:Double?=nil) {
        guard ready,!suspended else {return}
        let h=model
        let measured=ProcessInfo.processInfo.systemUptime
        h.clock=MotionClock.frameTime(presentation ?? measured,observed:measured,origin:h.origin,previous:h.clock)
        let now=h.clock
        if invisible || panelHiddenForDialog {setFPS(1);return}
        if now-lastPoll>=2 && !checking && !invisible && !test {
            lastPoll=now;checking=true
            queue.async { [weak self] in
                guard let self else {return}
                let reading=self.signals.read()
                DispatchQueue.main.async { [weak self] in
                    guard let self else {return}
                    self.checking=false
                    guard self.ready,!self.suspended,!self.invisible else {return}
                    self.model.process(reading)
                }
            }
        }
        h.audio.tick()
        let pointer=NSEvent.mouseLocation
        settleMotion()
        let current=artView.presentation(at:now)
        let frame=main.frame
        let relative=CGPoint(x:pointer.x-frame.minX,y:pointer.y-frame.minY)
        let inside=frame.contains(pointer) && anchor.outline(current,in:frame).contains(relative)
        if h.dragging {
            if let exited=exitedAt,now-exited>0.23 || (NSEvent.pressedMouseButtons&1==0 && now-lastDrag>0.24) {
                h.dragging=false;exitedAt=nil;hideAfter=now+0.8
            } else if now-lastDrag>1 && NSEvent.pressedMouseButtons&1==0 { h.dragging=false;hideAfter=now+0.8 }
        }
        if !inside {tuckedLock=false;visitor=nil}
        updateParkour(inside,pointer:pointer,pressed:NSEvent.pressedMouseButtons != 0)
        if let alarm=h.alertPending, !h.away && !h.dragging && !h.busy && !h.speaking {
            h.alertPending=nil
            if alarm == .charger {h.announce(.charger,"只剩 \(h.reading.battery ?? 0)% 啦，快接上电源。",6)}
            else {h.announce(.late,"夜深啦，今天就到这里好不好？",6)}
            if h.shape != .room && !h.small {show(.peek)}
            hideAfter=now+6
        }
        if !test && !h.away && !h.busy && !h.dragging {
            if inside {
                if h.shape == .tiny || h.shape == .tucked {
                    if visitor == nil { visitor=now }
                    if !tuckedLock && now>nextHover && now-(visitor ?? now)>0.11 {show(.peek)}
                }
                hideAfter=max(hideAfter,now+(h.shape == .room ? 1.1:0.32))
            } else if now>hideAfter && !h.pinned && NSEvent.pressedMouseButtons==0 && (h.shape == .peek || h.shape == .room) {
                fold()
            }
        }
        let rate=MotionClock.rate(home:h,transition:artView.isAnimating,travelling:runner != nil,
                                  maximum:animationFPS,saving:ProcessInfo.processInfo.isLowPowerModeEnabled)
        setFPS(rate)
        // The star on the notch travels slowly. Redrawing it on every runner
        // update would double the overlay traffic even on a ProMotion screen.
        if !test && !artView.isAnimating && (!h.away || now-lastDraw>=0.032) {
            if h.away || h.shape != .tiny || h.dragging {artView.redrawInk()}
            lastDraw=now
        }
    }
    func settleMotion() {
        guard let m=artView.motion else {return}
        if m.progress(at:model.clock)>=1 {
            artView.motion=nil
            main.hasShadow = model.shape != .tiny
            artView.refreshShelf()
        }
        artView.redrawInk()
        main.invalidateShadow()
    }
    func show(_ target:Shape,animated:Bool=true) {
        let old=model.shape
        if !test {model.clock=max(model.clock,ProcessInfo.processInfo.systemUptime-model.origin)}
        let now=model.clock
        let start=artView.presentation(at:now)
        model.shape=target
        model.hovered=nil
        artView.toolTip=nil
        let animate=animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && target != old && !invisible && main.isVisible
        let destination=anchor.pose(target)
        artView.motion=animate ? IslandMotion(from:start,to:destination,start:now,animated:true):nil
        if main.frame != anchor.surface {
            main.setFrame(anchor.surface,display:false)
            artView.needsDisplay=true
        }
        main.hasShadow = animate || target != .tiny
        artView.refreshShelf()
        artView.redrawInk()
        if !invisible && !suspended && !panelHiddenForDialog && !main.isVisible {main.orderFrontRegardless()}
        artView.displayIfNeeded()
        main.invalidateShadow()
        if invisible || panelHiddenForDialog {setFPS(1)}
        else {
            setFPS(MotionClock.rate(home:model,transition:animate,travelling:runner != nil,
                                    maximum:animationFPS,saving:ProcessInfo.processInfo.isLowPowerModeEnabled))
        }
    }
    func fold() {
        cancelParkour()
        let h=model
        h.pinned=false
        h.busy=false
        h.dragging=false
        h.hovered=nil
        h.until = -1
        tuckedLock=true
        nextHover=h.clock+0.55
        visitor=nil
        show(h.small ? .tiny:.tucked)
    }
    func enter() {
        cancelParkour()
        invisible=false
        tuckedLock=false
        if model.shape != .room {model.greeting()}
        show(.room)
        hideAfter=model.clock+4
    }
    func toggle() {
        if model.away {requestReturn();return}
        if model.shape == .room && !invisible {fold()} else {enter()}
    }
    func onDrag() {
        cancelParkour()
        let h=model
        h.dragging=true
        exitedAt=nil;lastDrag=h.clock
        if h.shape != .room && h.shape != .peek {show(.peek)}
        artView.refreshShelf()
        artView.needsDisplay=true
    }
    func dragLeft() {
        if model.dragging {exitedAt=model.clock}
    }
    func take(_ p:NSPasteboard)->Bool {
        guard let list=p.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL], !list.isEmpty else {dragLeft();return false}
        model.receive(list)
        exitedAt=nil
        if model.shape != .room && model.shape != .peek { show(.peek) }
        hideAfter=model.clock+3.8
        artView.refreshShelf()
        artView.needsDisplay=true
        return true
    }
}
