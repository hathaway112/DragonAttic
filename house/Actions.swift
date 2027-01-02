import AppKit
import UniformTypeIdentifiers

extension Companion {
    func createStatus() {
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        if let button=status.button {
            button.image=NSImage(systemSymbolName:"house.fill",accessibilityDescription:"白龙小屋")
            button.toolTip="白龙小屋 · 点击开关小屋，右键查看选项"
            button.target=self;button.action=#selector(statusPressed)
            button.sendAction(on:[.leftMouseUp,.rightMouseUp])
        }
    }
    @objc func statusPressed() {
        guard ready,!suspended else {return}
        if let chooser {chooser.makeKeyAndOrderFront(nil);return}
        if showingHelp {return}
        guard let event=NSApp.currentEvent else {toggle();return}
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            if let v=status.button {preferences(event,v)}
        } else if event.modifierFlags.contains(.shift) && !model.away {beginParkour(hunt:true)}
        else if event.modifierFlags.contains(.option) && !model.away {beginParkour()}
        else {toggle()}
    }
    func perform(_ action:Place,event:NSEvent?) {
        let h=model
        hideAfter=h.clock+3.6
        switch action {
        case .parkour:beginParkour()
        case .chase:beginParkour(hunt:true)
        case .window:h.stars()
        case .pet:h.pet()
        case .lamp,.bed:h.lamp()
        case .title,.fold:fold()
        case .pin:
            h.pinned.toggle()
            h.announce(.greeting,h.pinned ? "这次我就待在这里。":"鼠标移开后我会收起来。",2.2)
        case .music,.radio:
            h.audioTab=true
            if !h.music {h.announce(.greeting,"点「选歌播放」，或者给我打个拍子。",3.5)}
        case .shelf:h.audioTab=false
        case .files,.pick:selectFiles(audio:h.audioTab)
        case .undo:
            h.shelf.undo();h.announce(.greeting,"撤销啦，原文件还在老地方。",2.4)
        case .tap:h.tap()
        case .stop:
            h.clearMusic();h.announce(.greeting,"嗯，休息一下。",2)
        case .more:
            if let event {preferences(event,artView)}
        }
        artView.refreshShelf()
        artView.needsDisplay=true
    }
    func selectFiles(audio:Bool) {
        guard !model.busy && !test else {return}
        cancelParkour()
        model.busy=true
        let panel=NSOpenPanel()
        chooser=panel
        panel.title=audio ? "选择一首本地歌曲":"添加到白龙小屋暂存架"
        panel.prompt=audio ? "播放":"暂存"
        panel.message=audio ? "在小屋里播放选中的本地音频，龙娘会跟着声音摇摆。":"只保存本地文件位置，不移动或改写原件。"
        panel.canChooseDirectories = !audio
        panel.canChooseFiles=true
        panel.allowsMultipleSelection = !audio
        panel.canCreateDirectories=false
        panel.resolvesAliases=false
        if audio {panel.allowedContentTypes=[.audio]}
        main.orderOut(nil);setFPS(1)
        NSApp.activate(ignoringOtherApps:true)
        panel.begin { [weak self] result in
            guard let self else {return}
            self.chooser=nil
            let h=self.model
            h.busy=false
            self.invisible=false
            self.show(.room,animated:false)
            self.hideAfter=h.clock+4
            guard result == .OK,let first=panel.urls.first else {return}
            if audio {self.play(first)}
            else {h.receive(panel.urls)}
        }
    }
    func play(_ url:URL) {
        let h=model
        h.audioTab=true
        if h.audio.play(url) {
            h.sleeping=false
            h.tapEnd = -1;h.tappedBPM=nil;h.bops=[]
            h.announce(.greeting,"耳机戴好啦。",2.5)
        } else {h.announce(.greeting,"这首没法播放，换个本地音频试试？",4)}
    }
    func optionsMenu()->NSMenu {
        let m=NSMenu()
        m.autoenablesItems=false
        func row(_ name:String,_ tag:Int,_ enabled:Bool?=nil,_ icon:String?=nil)->NSMenuItem {
            let item=m.addItem(withTitle:name,action:#selector(option(_:)),keyEquivalent:"")
            item.target=self;item.tag=tag
            if let enabled {item.state=enabled ? .on:.off}
            if let icon {item.image=NSImage(systemSymbolName:icon,accessibilityDescription:nil)}
            return item
        }
        _=row(model.shape == .room && !invisible ? "收起小屋":"打开白龙小屋",1,nil,"house")
        _=row(model.away ? "叫龙娘回家":"去跑酷",10,nil,model.away ? "arrow.uturn.backward":"figure.run")
        if !model.away {
            let hunt=row("抓鼠标",13,nil,"cursorarrow.motionlines")
            hunt.toolTip="也可以按住 ⇧ 点刘海。等她抱稳，晃两下就能甩飞。"
        }
        _=row("暂存架  ·  \(model.shelf.count) 件",2,nil,"tray")
        if model.localMusic || model.manual { _=row("停止本地播放与节拍",9,nil,"stop.circle") }
        let songs=model.shelf.urls.filter{Jukebox.accepts($0)}
        if !songs.isEmpty {
            let slot=row("播放暂存的本地歌曲",0,nil,"music.note")
            let list=NSMenu()
            for song in songs {
                let item=list.addItem(withTitle:song.lastPathComponent,action:#selector(playFromShelf(_:)),keyEquivalent:"")
                item.target=self;item.representedObject=song
            }
            slot.submenu=list
        }
        m.addItem(.separator())
        let automatic=row("偶尔自动跑酷",11,model.autoParkour)
        automatic.toolTip="约每四分钟出门一次。低电量、熄灯、全屏或减弱动态效果时暂停。"
        let physics=row("窗沿惯性与踩空",14,model.windowPhysics)
        physics.toolTip="拖动窗户会跟着晃，突然抽走会先踏空，再落到下面的窗沿。"
        let cursor=row("偶尔主动抓鼠标",15,model.cursorPranks)
        cursor.toolTip="偶尔从刘海扑向停下的鼠标。跑酷时也能用指针引她过来。关闭后仍能手动玩。"
        _=row("收起时只留细缝",3,model.small)
        _=row("跟随音乐播放器摇摆",4,model.autoMusic)
        _=row("低电量和深夜提醒",5,model.reminders)
        let login=test ? .notRegistered:LoginItem.status
        let startup=row(login == .requiresApproval ? "登录时自动启动（待允许）":"登录时自动启动",12,login == .enabled)
        startup.toolTip="登录这台 Mac 时在刘海下方安静启动。"
        if login == .requiresApproval {startup.state = .mixed}
        _=row(invisible ? "显示在刘海下方":"暂时隐藏刘海小屋",6)
        m.addItem(.separator())
        _=row("怎么玩",7,nil,"questionmark.circle")
        _=row("退出白龙小屋",8,nil,"power")
        return m
    }
    @objc func playFromShelf(_ sender:NSMenuItem) {
        guard let url=sender.representedObject as? URL else {return}
        enter();play(url)
    }
    func preferences(_ event:NSEvent,_ view:NSView) {
        model.busy=true
        NSMenu.popUpContextMenu(optionsMenu(),with:event,for:view)
        if chooser == nil {model.busy=false}
        hideAfter=model.clock+3.5
    }
    @objc func option(_ sender:NSMenuItem) {
        let h=model
        switch sender.tag {
        case 1:if h.away {enter()} else {toggle()}
        case 2:h.audioTab=false;enter()
        case 3:
            h.small.toggle()
            if h.away {break}
            if h.shape != .room {fold()}
            else {h.announce(.greeting,h.small ? "收起后碰一下细缝就能找我。":"又能探头看你啦！",3)}
        case 4:h.autoMusic.toggle()
        case 5:
            h.reminders.toggle()
            if !h.reminders {
                h.alertPending=nil
                if h.activity == .charger || h.activity == .late {h.until = -1}
            }
        case 6:
            if invisible {invisible=false;fold()}
            else {
                invisible=true;fold();main.orderOut(nil);setFPS(1)
            }
        case 7:
            DispatchQueue.main.async { [weak self] in self?.help() }
        case 8:NSApp.terminate(nil)
        case 9:h.clearMusic()
        case 10:if h.away {requestReturn()} else {beginParkour()}
        case 11:h.autoParkour.toggle();nextOuting=h.clock+240
        case 12:toggleLogin()
        case 13:if !h.away {beginParkour(hunt:true)}
        case 14:
            h.windowPhysics.toggle()
            runner?.trip.physicsEnabled=h.windowPhysics
        case 15:
            h.cursorPranks.toggle()
            runner?.trip.canMeetCursor=h.cursorPranks && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            invitation.postpone(h.clock)
            if !h.cursorPranks && ((automaticOuting && huntRequested) || (!huntRequested && runner?.trip.usingCursor==true)) {
                requestReturn()
            }
        default:break
        }
        if [3,4,5,11,14,15].contains(sender.tag) {h.save()}
    }
    func help() {
        guard !panelHiddenForDialog else {return}
        if model.away {fold()}
        let a=NSAlert()
        a.messageText="白龙小屋"
        a.informativeText="""
        点刘海下的小龙娘或菜单栏的小屋就能开门。碰龙角、月亮、蘑菇灯和收音机试试看。图钉能固定房间，右键可以设置「登录时自动启动」或退出。

        点「去跑酷」或按住 ⌥ 点刘海。等她跑上窗沿，慢拖窗口会跟着晃，突然抽走她就会踩空。点刘海可以随时叫她回来。

        点「抓鼠标」或按住 ⇧ 点刘海，然后把指针移到桌面。等她抱紧，快速来回晃两下就能甩飞，单击也会松手。右键可以关闭「偶尔主动抓鼠标」和「窗沿惯性与踩空」。

        把文件或文件夹拖到刘海上，或点暂存架的加号添加。向外拖动可以复制，双击在访达中定位。叉号只移出暂存记录，回转箭头可撤销。文件位置保存在本机，原件不会跟着移动。

        音乐盒可播放你选择的本地音频并跟随声音律动。也可连点「打拍子」设定五分钟节拍。识别到网易云、Apple Music 等播放器输出时会自动摇摆，不录制系统声音。

        电池不高于 20% 且未接电源时会提醒。深夜为 23 点到早上 6 点。收成细缝后，指针靠近依然能展开。
        """
        a.addButton(withTitle:"知道啦")
        showingHelp=true;model.busy=true;main.orderOut(nil);setFPS(1)
        NSApp.activate(ignoringOtherApps:true)
        a.runModal()
        showingHelp=false;model.busy=false
        enter()
    }
}
