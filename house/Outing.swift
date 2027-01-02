import AppKit
import QuartzCore

/// A single stationary, transparent host. Only the small sprite layer allocates
/// a raster surface. Its position and contents are submitted together.
private final class RunnerView:NSView,CALayerDelegate {
    let painter:AtticArt
    let trip:RooftopTrip
    let sprite=CALayer()
    var origin=CGPoint.zero
    init(frame:NSRect,art:AtticArt,trip:RooftopTrip) {
        self.painter=art;self.trip=trip
        super.init(frame:frame)
        let root=CALayer()
        root.masksToBounds=true
        layer=root;wantsLayer=true
        sprite.anchorPoint = .zero
        sprite.bounds=CGRect(x:0,y:0,width:238,height:234)
        sprite.delegate=self
        root.addSublayer(sprite)
        setAccessibilityElement(false)
    }
    required init?(coder:NSCoder) {fatalError()}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    func show(in arena:CGRect,scale:CGFloat) {
        let f=trip.pose.foot
        origin=CGPoint(x:(f.x*scale).rounded()/scale-119,y:(f.y*scale).rounded()/scale-111)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contentsScale=scale
        sprite.position=CGPoint(x:origin.x-arena.minX,y:origin.y-arena.minY)
        sprite.setNeedsDisplay()
        sprite.displayIfNeeded()
        CATransaction.commit()
    }
    func draw(_ layer:CALayer,in c:CGContext) {
        c.clear(layer.bounds)
        c.saveGState()
        c.translateBy(x:-origin.x,y:-origin.y)
        painter.drawRunner(trip,in:c)
        c.restoreGState()
    }
    func detach() {sprite.delegate=nil;sprite.removeFromSuperlayer()}
}

final class RunningCompanion {
    let trip:RooftopTrip
    let panel:FloatingPanel
    private let view:RunnerView
    private let primaryTop:CGFloat
    private var lastTime:Double,lastCheck:Double
    private var scanning=false
    private var followingUntil:Double=0
    private let survey=DispatchQueue(label:"DragonAttic.VisibleWindows",qos:.utility)
    private var active=true
    private var previousWindows:[PlayWindow]
    init(_ art:AtticArt,trip:RooftopTrip,primaryTop:CGFloat,now:Double,windows:[PlayWindow]) {
        self.trip=trip
        previousWindows=windows;self.primaryTop=primaryTop
        lastTime=now;lastCheck=now
        let box=trip.course.field.insetBy(dx:-3,dy:0).integral
        view=RunnerView(frame:CGRect(origin:.zero,size:box.size),art:art,trip:trip)
        panel=FloatingPanel(box,"白龙小屋 · 跑酷")
        panel.ignoresMouseEvents=true
        panel.acceptsMouseMovedEvents=false
        panel.level=NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue+1)
        panel.hasShadow=false
        panel.animationBehavior = .none
        panel.contentView=view
        render()
        panel.orderFrontRegardless()
    }
    func update(_ now:Double,pointer:CGPoint?,pressed:Bool) {
        guard active else {return}
        // Sample rapidly during an actual drag, then back off on a still desk.
        // Only one background request may be in flight at any time.
        let tracking=pressed || now<followingUntil
        let interval:Double=tracking ? 1.0/32 : 0.115
        if !scanning && now-lastCheck>=interval && !trip.returning {
            scanning=true;lastCheck=now
            let top=primaryTop
            survey.async { [weak self] in
                let windows=PlayWindow.read(primaryTop:top)
                DispatchQueue.main.async { [weak self] in
                    guard let self,self.active else {return}
                    self.scanning=false
                    if self.previousWindows != windows {
                        self.followingUntil=self.lastTime+0.42
                        self.trip.refresh(windows)
                        self.previousWindows=windows
                    }
                }
            }
        }
        trip.tick(now-lastTime,pointer:pointer,pressed:pressed)
        lastTime=now
        if !trip.done {render()}
    }
    private func render() {
        view.show(in:panel.frame,scale:panel.backingScaleFactor)
    }
    func stop() {
        active=false
        panel.orderOut(nil)
        view.detach()
        panel.contentView=nil
        panel.close()
    }
}

extension Companion {
    func beginParkour(automatic:Bool=false,hunt:Bool=false) {
        let h=model
        guard ready,!suspended,!h.away,!h.dragging,!panelHiddenForDialog,let screen=display(),let top=NSScreen.screens.first?.frame.maxY else {return}
        if !test {h.clock=max(h.clock,ProcessInfo.processInfo.systemUptime-h.origin)}
        if automatic && PlayWindow.read(primaryTop:top).contains(where:{$0.box.contains(screen.frame.insetBy(dx:2,dy:2))}) {
            nextOuting=h.clock+60;invitation.postpone(h.clock,delay:60);return
        }
        let course=WindowCourse(visible:screen.visibleFrame,anchor:anchor)
        guard course.field.height>160,course.field.width>220 else {return}
        invisible=false;h.pinned=false;h.sleeping=false;h.until = -1
        huntRequested=hunt;automaticOuting=automatic
        h.outing = .departing
        visitor=nil;tuckedLock=true
        show(.tiny)
        artView.setAccessibilityLabel("白龙小屋，点一下叫龙娘回家")
    }
    func requestReturn() {
        guard model.away else {return}
        if let runner {
            runner.trip.recall()
            model.outing = .returning
            if model.shape != .tiny {show(.tiny)}
        } else {
            cancelParkour();fold()
        }
    }
    func cancelParkour() {
        guard model.away || runner != nil else {return}
        if huntRequested || runner?.trip.chased == true {
            invitation.postpone(model.clock)
        }
        runner?.stop();runner=nil
        huntRequested=false;automaticOuting=false
        model.outing = .inside
        nextOuting=model.clock+240
        artView.setAccessibilityLabel("白龙小屋，点开或拖入文件暂存")
    }
    @objc func stopForSpaceChange(_ note:Notification) {
        guard ready else {return}
        let wasPaused=suspended
        switch note.name {
        case NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
             NSWorkspace.sessionDidResignActiveNotification: pauses.insert(note.name)
        case NSWorkspace.didWakeNotification: pauses.remove(NSWorkspace.willSleepNotification)
        case NSWorkspace.screensDidWakeNotification: pauses.remove(NSWorkspace.screensDidSleepNotification)
        case NSWorkspace.sessionDidBecomeActiveNotification: pauses.remove(NSWorkspace.sessionDidResignActiveNotification)
        default: break
        }
        // Screen, session and machine notifications can be interleaved.
        // Never restart timers with a second pause still outstanding.
        if model.away {
            cancelParkour()
            model.shape=model.small ? .tiny:.tucked
            show(model.shape,animated:false)
        }
        if suspended {
            resetFrameClock()
            main.orderOut(nil)
        } else if wasPaused {
            model.alertPending=nil
            lastPoll = -3
            applicationDidChangeScreenParameters(note)
        }
        nextOuting=ProcessInfo.processInfo.systemUptime-model.origin+240
        invitation.postpone(ProcessInfo.processInfo.systemUptime-model.origin)
    }
    func updateParkour(_ inside:Bool,pointer:CGPoint?=nil,pressed:Bool=false) {
        let h=model
        if !h.away {
            let readyToPlay = !test && !inside && !h.busy && !h.speaking && h.alertPending==nil &&
                !h.dragging && !h.sleeping && !h.low && !h.pinned && !artView.isAnimating &&
                (h.shape == .tucked || h.shape == .tiny) && !pressed
            let wantsRun=h.autoParkour && h.clock>=nextOuting
            let wantsHunt=h.cursorPranks && h.clock>=invitation.next
            let allowed=readyToPlay && (wantsRun || wantsHunt) &&
                !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
            let hunt=invitation.ready(pointer,at:h.clock,eligible:allowed && wantsHunt)
            if hunt,let pointer,let screen=display(),screen.visibleFrame.insetBy(dx:49,dy:92).contains(pointer) {
                invitation.postpone(h.clock)
                beginParkour(automatic:true,hunt:true)
            } else if allowed && wantsRun {
                nextOuting=h.clock+240
                beginParkour(automatic:true)
            }
            return
        }
        if h.outing == .departing && !artView.isAnimating {
            guard let screen=display(),let top=NSScreen.screens.first?.frame.maxY else {cancelParkour();fold();return}
            let course=WindowCourse(visible:screen.visibleFrame,anchor:anchor)
            let windows=PlayWindow.read(primaryTop:top)
            let trip=RooftopTrip(course:course,windows:windows,seed:outingIndex,physics:h.windowPhysics,
                                 hunt:huntRequested,automatic:automaticOuting,
                                 canMeetCursor:h.cursorPranks && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            runner=RunningCompanion(art,trip:trip,primaryTop:top,now:h.clock,windows:windows)
            outingIndex+=1;h.outing = .running
        }
        guard let runner else {return}
        runner.update(h.clock,pointer:inside || h.busy ? nil:pointer,pressed:pressed)
        if runner.trip.done {cancelParkour();fold();return}
        if runner.trip.returning {h.outing = .returning}
        if h.returning || runner.trip.age<1.65 {
            if h.shape != .tiny {show(.tiny)}
            return
        }
        if inside {
            if h.shape == .tiny && !tuckedLock {show(.tucked)}
            hideAfter=h.clock+0.25
        } else if h.clock>hideAfter && h.shape != .tiny {show(.tiny)}
    }
}
