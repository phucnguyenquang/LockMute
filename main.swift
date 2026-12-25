import CoreAudio
import ServiceManagement
import AppKit


final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let version = "Version 2.0"
    let prefs = UserDefaults.standard
    var dock = false
    var bar = true
    var paused = false
    var login = true
    var notice = ""
    var statusText: String {
        return paused ? "Protection paused" : "Protection active"
    }
    lazy var panel: FloatingPanel = {
        let panel = FloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.delegate = self
        panel.title = "LockMute"
        return panel
    }()
    var item: NSStatusItem?
    var host: Controls? { panel.contentView as? Controls }
    var changing = false
    var anchored = false
    func applicationDidFinishLaunching(_ note: Notification) {
        DistributedNotificationCenter.default().postNotificationName(Notification.Name(Bundle.main.bundleIdentifier!+".started"),object:nil,userInfo:nil,deliverImmediately:true)
        prefs.register(defaults:["showBar":true])
        dock = prefs.bool(forKey:"showDock")
        bar = prefs.bool(forKey:"showBar")
        paused = prefs.bool(forKey:"paused")
        if NSRunningApplication.runningApplications(withBundleIdentifier:"local.lockmute.v3").count > 0 { exit(2) }
        startEngine(paused)
        refreshLogin(resizePanel:false)
        let menu = NSMenu()
        let appItem = menu.addItem(withTitle:"LockMute",action:nil,keyEquivalent:"")
        let appMenu = NSMenu()
        appMenu.addItem(withTitle:"Settings…",action:#selector(openSettings),keyEquivalent:",").target = self
        appMenu.addItem(withTitle:"Quit LockMute",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        appItem.submenu = appMenu
        NSApp.mainMenu = menu
        applyBar()
        NSApp.setActivationPolicy(dock ? .regular : .accessory)
        if !CommandLine.arguments.contains("--background") { show(false) }
    }
    func setPause(_ flag: Bool) {
        guard updateProtection(flag) else { notice = "Unlock your Mac before changing protection."; resize(); return }
        paused = flag
        prefs.set(flag,forKey:"paused")
        updateIcon()
    }
    func setLogin(_ flag: Bool) {
        changeLogin(flag)
        refreshLogin()
    }
    func setDock(_ flag: Bool) {
        changing = true
        if NSApp.setActivationPolicy(flag ? .regular : .accessory) {
            dock = flag
            prefs.set(flag,forKey:"showDock")
        }
        resize()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25) { [self] in
            changing = false
            if panel.isVisible { panel.makeKeyAndOrderFront(nil) }
        }
    }
    func setBar(_ flag: Bool) {
        bar = flag
        prefs.set(flag,forKey:"showBar")
        applyBar()
        resize()
    }
    func applyBar() {
        if bar && item == nil {
            item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
            item?.button?.target = self
            item?.button?.action = #selector(togglePanel)
            updateIcon()
        } else if !bar, let old = item {
            NSStatusBar.system.removeStatusItem(old)
            item = nil
            anchored = false
        }
    }
    func updateIcon() {
        let image = NSImage(systemSymbolName:paused ? "pause.circle" : "speaker.slash.fill",accessibilityDescription:"LockMute")
        image?.isTemplate = true
        item?.button?.image = image
        item?.button?.toolTip = "LockMute · " + statusText
    }
    func resize() {
        DispatchQueue.main.async { [self] in
            guard let host else { return }
            let top = panel.frame.maxY
            host.refresh()
            panel.setContentSize(host.frame.size)
            panel.setFrameTopLeftPoint(NSPoint(x:panel.frame.minX,y:top))
        }
    }
    @objc func togglePanel() {
        if panel.isVisible && anchored { panel.orderOut(nil) } else { show(true) }
    }
    @objc func openSettings() { show(false) }
    func show(_ fromBar: Bool) {
        refreshLogin()
        let view = host ?? Controls(self)
        view.refresh()
        panel.setContentSize(view.frame.size)
        if panel.contentView !== view { panel.contentView = view }
        anchored = fromBar
        if fromBar, let w = item?.button?.window, let screen = w.screen {
            let area = screen.visibleFrame
            let x = max(area.minX+6,min(w.frame.midX-panel.frame.width/2,area.maxX-panel.frame.width-6))
            panel.setFrameTopLeftPoint(NSPoint(x:x,y:min(area.maxY,w.frame.minY)-6))
        } else {
            panel.center()
        }
        NSApp.activate(ignoringOtherApps:true)
        panel.makeKeyAndOrderFront(nil)
    }
    func windowDidResignKey(_ notification: Notification) {
        if anchored && !changing && item?.button?.window?.frame.contains(NSEvent.mouseLocation) != true {
            panel.orderOut(nil)
        }
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        show(false)
        return true
    }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        guard finishProtection() else {
            notice = "Couldn’t quit safely. Unlock your Mac and check audio restoration."
            show(false)
            return .terminateCancel
        }
        return .terminateNow
    }
}

func report() {
    print("service",loginService.status == .enabled ? "enabled" : String(loginService.status.rawValue),"locked",sessionLocked() as Any,"routes",active())
    for d in outputs() {
        let m = d.controls(mute), v = d.controls(volume)
        print(d.id,name(d.id,kAudioObjectPropertyName) ?? "?", "channels",d.channels,"mute",m.map(\.value),"volume",v.map(\.value),"method",plan(m,v,d.channels).map { $0.method == mute ? "mute" : "volume" } ?? "unsupported")
    }
}
switch CommandLine.arguments.dropFirst().first {
case "register":
    if loginService.status != .enabled && loginService.status != .requiresApproval { try loginService.register() }
    report(); exit(0)
case "unregister":
    if loginService.status == .enabled || loginService.status == .requiresApproval { try loginService.unregister() }
    report(); exit(0)
case "status": report(); exit(0)
case "restore":
    guard sessionLocked() == false else { print("Unlock before restoration."); exit(3) }
    exclusive()
    if !finishProtection() || !journal.isEmpty { print("Pending devices",journal.count); exit(3) }
    exit(0)
case "test":
    runTests()
    exit(0)
default: break
}
let application = NSApplication.shared
let controller = Controller()
application.delegate = controller
application.run()
