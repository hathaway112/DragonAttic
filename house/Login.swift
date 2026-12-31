import AppKit
import ServiceManagement

/// The operating system is the only source of truth. No parallel launch agent
/// or preference that could disagree with System Settings.
enum LoginItem {
    static var status:SMAppService.Status {SMAppService.mainApp.status}
    static func state(_ value:SMAppService.Status)->String {
        switch value {
        case .enabled: return "enabled"
        case .notRegistered: return "notRegistered"
        case .requiresApproval: return "requiresApproval"
        case .notFound: return "notFound"
        @unknown default: return "unknown"
        }
    }
    static func configure(_ enable:Bool) throws {
        let service=SMAppService.mainApp
        if enable {
            if service.status != .enabled && service.status != .requiresApproval {try service.register()}
        } else if service.status == .enabled || service.status == .requiresApproval {
            try service.unregister()
        }
    }
    static func loginEvent(_ event:NSAppleEventDescriptor?)->Bool {
        guard let event, event.eventID==AEEventID(kAEOpenApplication) else {return false}
        let kind=event.paramDescriptor(forKeyword:AEKeyword(keyAEPropData))?.enumCodeValue
        return kind==OSType(keyAELaunchedAsLogInItem)
    }
    static var startQuietly:Bool {
        loginEvent(NSAppleEventManager.shared().currentAppleEvent) || CommandLine.arguments.contains("--compact")
    }
    static func handleCommand() {
        let args=CommandLine.arguments
        guard args.count==2, args[1]=="--login-status" || args[1]=="--enable-login" else {return}
        guard Bundle.main.bundleIdentifier=="local.mafty.DragonAttic" else {exit(3)}
        do {
            if args[1]=="--enable-login" {try configure(true)}
            let actual=status
            print("Login item",state(actual),Bundle.main.bundlePath)
            exit(args[1]=="--login-status" || actual == .enabled ? 0:2)
        } catch {
            print("Registration error",error,"status",state(status))
            exit(1)
        }
    }
}

extension Companion {
    func toggleLogin() {
        guard !test else {return}
        if LoginItem.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
            return
        }
        do {
            let wanted=LoginItem.status != .enabled
            try LoginItem.configure(wanted)
            if LoginItem.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems();return}
            if (LoginItem.status == .enabled) == wanted {return}
        } catch {
            NSLog("Login item change failed (%ld)",(error as NSError).code)
        }
        let alert=NSAlert()
        alert.messageText="登录项没有更新"
        alert.informativeText="请把白龙小屋放入「应用程序」后再试，或在系统设置中检查登录项。"
        alert.addButton(withTitle:"打开系统设置")
        alert.addButton(withTitle:"关闭")
        if alert.runModal() == .alertFirstButtonReturn {SMAppService.openSystemSettingsLoginItems()}
    }
}
