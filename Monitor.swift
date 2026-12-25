// This separate login agent never opens an audio device. Unregistering it leaves the UI running.
import AppKit
let workspace = NSWorkspace.shared
// launchd can set argv[0] to a short name.
var pathSize: UInt32 = 0
_NSGetExecutablePath(nil,&pathSize)
var pathBuffer = [CChar](repeating:0,count:Int(pathSize))
guard _NSGetExecutablePath(&pathBuffer,&pathSize) == 0 else { exit(1) }
let appURL = URL(fileURLWithPath:String(cString:pathBuffer)).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
let marker = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/LockMute/quit-v4")
let identifier = "local.lockmute.v4"
var observed: DispatchSourceProcess?
@Sendable func isOurApp(_ app:NSRunningApplication) -> Bool {
    app.bundleIdentifier == identifier && app.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path == appURL.path
}
func watch(_ app:NSRunningApplication) {
    let pid = app.processIdentifier
    guard isOurApp(app), pid > 0, observed?.handle != UInt(pid) else { return }
    observed?.cancel()
    if !app.isTerminated { try? FileManager.default.removeItem(at:marker) }
    let source = DispatchSource.makeProcessSource(identifier:pid,eventMask:.exit,queue:.main)
    source.setEventHandler {
        guard observed?.handle == UInt(pid) else { return }
        observed?.cancel()
        observed = nil
        if (try? String(contentsOf:marker,encoding:.utf8)) == String(pid) {
            try? FileManager.default.removeItem(at:marker)
            return
        }
        exit(1)
    }
    observed = source
    source.resume()
}
func ensureRunning() {
    if let app = NSRunningApplication.runningApplications(withBundleIdentifier:identifier).first(where:isOurApp) {
        watch(app)
        return
    }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = false
    config.arguments = ["--background"]
    workspace.openApplication(at:appURL,configuration:config) { app,_ in
        DispatchQueue.main.async {
            guard let app, isOurApp(app) else { exit(1) }
            watch(app)
        }
    }
}
// On a manual reopen after Quit, resolve the signed bundle by its own path.
DistributedNotificationCenter.default().addObserver(forName:Notification.Name(identifier+".started"),object:nil,queue:.main) { _ in
    if let app = NSRunningApplication.runningApplications(withBundleIdentifier:identifier).first(where:isOurApp) {
        watch(app)
    }
}
ensureRunning()
RunLoop.main.run()
