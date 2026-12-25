import AppKit
import ServiceManagement

let loginService = SMAppService.agent(plistName:"local.lockmute.agent.v4.plist")

func recordCleanExit() -> Bool {
    let marker = dir.appendingPathComponent("quit-v4")
    do {
        try Data(String(getpid()).utf8).write(to:marker,options:.atomic)
        return true
    } catch { return false }
}

extension Controller {
    func refreshLogin(resizePanel: Bool = true) {
        let state = loginService.status
        login = state == .enabled || state == .requiresApproval
        if state == .requiresApproval {
            notice = "Allow LockMute in System Settings → General → Login Items & Extensions."
        } else if notice.hasPrefix("Allow LockMute") { notice = "" }
        if resizePanel { resize() }
    }
    func changeLogin(_ enabled: Bool) {
        do {
            notice = ""
            if enabled { try loginService.register() }
            else { try loginService.unregister() }
        } catch {
            notice = "Couldn’t update login settings. Check Login Items & Extensions in System Settings."
        }
    }
}
