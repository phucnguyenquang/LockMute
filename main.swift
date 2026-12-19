import AppKit
import CoreAudio
import ServiceManagement

let label = "local.lockmute.agent.v2"
let service = SMAppService.agent(plistName: label + ".plist")
let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/LockMute")
let file = dir.appendingPathComponent("state.json")
let system = AudioObjectID(kAudioObjectSystemObject)
let outScope = kAudioDevicePropertyScopeOutput
let global = kAudioObjectPropertyScopeGlobal
let mute = kAudioDevicePropertyMute
let volume = kAudioDevicePropertyVolumeScalar
typealias Addr = AudioObjectPropertyAddress
func addr(_ s: UInt32, _ scope: UInt32 = global, _ e: UInt32 = 0) -> Addr {
    Addr(mSelector:s,mScope:scope,mElement:e)
}
func readValue<T>(_ id: UInt32, _ a: Addr, _ initial: T) -> T? {
    var a = a, value = initial, size = UInt32(MemoryLayout<T>.size)
    let result = withUnsafeMutableBytes(of:&value) {
        AudioObjectGetPropertyData(id,&a,0,nil,&size,$0.baseAddress!)
    }
    return result == 0 && size == MemoryLayout<T>.size ? value : nil
}
func name(_ id: UInt32,_ key: UInt32) -> String? {
    guard let ref = readValue(id,addr(key),Optional<Unmanaged<CFString>>.none) ?? nil else { return nil }
    return ref.takeRetainedValue() as String
}
func writable(_ id: UInt32,_ a: Addr) -> Bool {
    var a = a, yes = DarwinBoolean(false)
    return AudioObjectIsPropertySettable(id,&a,&yes) == 0 && yes.boolValue
}
func devices() -> [UInt32] {
    var a = addr(kAudioHardwarePropertyDevices), n:UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system,&a,0,nil,&n) == 0, n > 0 else { return [] }
    var ids = [UInt32](repeating:0,count:Int(n)/4)
    guard AudioObjectGetPropertyData(system,&a,0,nil,&n,&ids) == 0 else { return [] }
    return Array(ids.prefix(Int(n)/4))
}
struct Control: Codable, Equatable {
    let kind: UInt32
    let channel: UInt32
    let value: Float
    var address: Addr { addr(kind,outScope,channel) }
}
struct Device {
    let id: UInt32
    let uid: String
    let channels: Int
    func controls(_ kind: UInt32) -> [Control] {
        var result = [Control]()
        for ch in 0...UInt32(channels) {
            let a = addr(kind,outScope,ch)
            guard writable(id,a) else { continue }
            let v = kind == mute ? readValue(id,a,UInt32(0)).map { Float($0) } : readValue(id,a,Float(0))
            if let v, v.isFinite {
                let c = Control(kind:kind,channel:ch,value:v)
                if ch == 0 { return [c] }
                result.append(c)
            }
        }
        return result
    }
    func set(_ c: Control, _ v: Float) -> Bool {
        var a = c.address, bits = c.kind == mute ? UInt32(v != 0 ? 1 : 0) : v.bitPattern
        return AudioObjectSetPropertyData(id,&a,0,nil,4,&bits) == 0
    }
}
func outputs() -> [Device] {
    devices().compactMap { id in
        var a = addr(kAudioDevicePropertyStreamConfiguration,outScope), n:UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id,&a,0,nil,&n) == 0, n >= 4 else { return nil }
        let p = UnsafeMutableRawPointer.allocate(byteCount:Int(n),alignment:8)
        defer { p.deallocate() }
        guard AudioObjectGetPropertyData(id,&a,0,nil,&n,p) == 0 else { return nil }
        let count = UnsafeMutableAudioBufferListPointer(p.assumingMemoryBound(to:AudioBufferList.self)).reduce(0) { $0 + Int($1.mNumberChannels) }
        guard count > 0, let uid = name(id,kAudioDevicePropertyDeviceUID) else { return nil }
        return Device(id:id,uid:uid,channels:count)
    }
}
let routes = [kAudioHardwarePropertyDefaultOutputDevice,kAudioHardwarePropertyDefaultSystemOutputDevice]
func active() -> [UInt32] { routes.compactMap { readValue(system,addr($0),UInt32(0)) } }
struct Snapshot: Codable {
    let controls: [Control]
    let method: UInt32
}
typealias Journal = [String:Snapshot]
func plan(_ m:[Control],_ v:[Control],_ count:Int) -> Snapshot? {
    func full(_ list:[Control]) -> Bool { list.first?.channel == 0 || list.count == count }
    guard full(m) || full(v) else { return nil }
    return Snapshot(controls:m+v,method:full(m) ? mute : volume)
}
func changes(_ saved: Snapshot,_ current:[Control],_ locked:Bool) -> [Control]? {
    var writes = [Control]()
    for c in saved.controls.sorted(by:{ $0.kind == volume && $1.kind == mute }) {
        if locked && c.kind != saved.method { continue }
        guard let now = current.first(where:{ $0.kind == c.kind && $0.channel == c.channel }) else { return nil }
        let target:Float = locked ? (c.kind == mute ? 1 : 0) : c.value
        if abs(now.value-target) > 0.00001 { writes.append(Control(kind:c.kind,channel:c.channel,value:target)) }
    }
    return writes
}
func sessionLocked() -> Bool? {
    guard let d = CGSessionCopyCurrentDictionary() as? [String:Any], d["kCGSessionLoginDoneKey"] as? Bool == true else { return nil }
    return d["CGSSessionScreenIsLocked"] as? Bool ?? false
}
func save(_ j:Journal) throws {
    try JSONEncoder().encode(j).write(to:file,options:.atomic)
}
var journal = Journal()
var locked:Bool?
var watched = Set<UInt32>()
var pending: DispatchWorkItem?
var retries = 0
var stopping = false
func schedule(_ delay:Double = 0.04) {
    pending?.cancel()
    let task = DispatchWorkItem { pending = nil; reconcile() }
    pending = task
    DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:task)
}
var eventQueued = false
let callback: AudioObjectPropertyListenerBlock = { _,_ in
    if !eventQueued {
        eventQueued = true
        queue.asyncAfter(deadline:.now()+0.01) { eventQueued = false; reconcile() }
    }
}
let queue = DispatchQueue.main
func watch(_ ids:Set<UInt32>) {
    for id in watched.symmetricDifference(ids) {
        for key in [mute,volume] {
            var a = addr(key,outScope,kAudioObjectPropertyElementWildcard)
            if ids.contains(id) { AudioObjectAddPropertyListenerBlock(id,&a,queue,callback) }
            else { AudioObjectRemovePropertyListenerBlock(id,&a,queue,callback) }
        }
    }
    watched = ids
}
func reconcile() {
    if !stopping { locked = sessionLocked() ?? locked }
    guard let locked else { schedule(1); return }
    let ids = Set(active())
    let list = outputs()
    watch(locked ? ids.subtracting([0]) : [])
    var retry = locked && !ids.isSubset(of:Set(list.map(\.id)))
    for d in list {
        if locked && !ids.contains(d.id) { continue }
        if !locked && journal[d.uid] == nil { continue }
        let m = d.controls(mute), v = d.controls(volume)
        if journal[d.uid] == nil {
            guard let s = plan(m,v,d.channels) else { retry = true; continue }
            var next = journal
            next[d.uid] = s
            do { try save(next); journal = next } catch { NSLog("LockMute snapshot failed"); retry = true; continue }
        }
        guard let s = journal[d.uid], let writes = changes(s,m+v,locked) else { retry = true; continue }
        if !writes.isEmpty {
            for c in writes {
                if !d.set(c,c.value) { break }
            }
            retry = true
        } else if !locked {
            var next = journal
            next.removeValue(forKey:d.uid)
            do { try save(next); journal = next } catch { retry = true }
        }
    }
    if retry && retries < 6 { retries += 1; schedule(0.2*Double(retries)) }
    if !retry { retries = 0 }
}
func exclusive() {
    umask(0o077)
    do { try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700]) }
    catch { exit(1) }
    let fd = open(dir.appendingPathComponent("instance").path,O_CREAT|O_RDWR|O_NOFOLLOW,0o600)
    guard fd >= 0, flock(fd,LOCK_EX|LOCK_NB) == 0 else { print("Instance busy or inaccessible"); exit(2) }
    if FileManager.default.fileExists(atPath:file.path) {
        do { journal = try JSONDecoder().decode(Journal.self,from:Data(contentsOf:file)) }
        catch { NSLog("LockMute unreadable journal"); exit(1) }
    }
}
func report() {
    print("service",service.status == .enabled ? "enabled" : String(service.status.rawValue),"locked",sessionLocked() as Any,"routes",active())
    for d in outputs() {
        let m = d.controls(mute), v = d.controls(volume)
        print(d.id,name(d.id,kAudioObjectPropertyName) ?? "?", "channels",d.channels,"mute",m.map(\.value),"volume",v.map(\.value),"method",plan(m,v,d.channels).map { $0.method == mute ? "mute" : "volume" } ?? "unsupported")
    }
}
switch CommandLine.arguments.dropFirst().first {
case "register":
    if service.status != .enabled && service.status != .requiresApproval { try service.register() }
    report()
case "unregister":
    if service.status == .enabled || service.status == .requiresApproval { try service.unregister() }
    report()
case "status": report()
case "restore":
    exclusive()
    stopping = true
    locked = false
    for _ in 0..<6 { reconcile(); if journal.isEmpty { break }; usleep(150000) }
    print("Pending devices",journal.count)
    if !journal.isEmpty { exit(3) }
case "run":
    exclusive()
    // Keep the main run loop alive without creating an application or windows.
    for key in ["com.apple.screenIsLocked","com.apple.screenIsUnlocked"] {
        DistributedNotificationCenter.default().addObserver(forName:Notification.Name(key),object:nil,queue:.main) { _ in
            retries = 0
            reconcile()
            schedule(0.25)
        }
    }
    NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didWakeNotification,object:nil,queue:.main) { _ in schedule() }
    for key in routes + [kAudioHardwarePropertyDevices] {
        var a = addr(key)
        AudioObjectAddPropertyListenerBlock(system,&a,queue,callback)
    }
    reconcile()
    RunLoop.main.run()
case "test":
    runTests()
default: report()
}
