// Scope: Core Audio mute and volume controls. The first matching channel wins.
func methodFor(_ m: [Control], _ v: [Control], _ count: Int) -> UInt32? {
    if m.count == count || m.first?.channel == 0 { return mute }
    if v.count == count || v.first?.channel == 0 { return volume }
    return nil
}

func plan(_ m: [Control], _ v: [Control], _ count: Int) -> Snapshot? {
    guard let method = methodFor(m, v, count) else { return nil }
    let controls = m.isEmpty ? v : (v.isEmpty ? m : m + v)
    return Snapshot(controls: controls, method: method)
}

// Keep caller-owned storage between events. Failure invalidates every staged write.
func fillWrites(_ saved: [Control], _ method: UInt32, _ current: [Control],
                _ locked: Bool, _ writes: inout [Control]) -> Bool {
    writes.removeAll(keepingCapacity: true)
    // Stable volume-before-mute restoration without sorting or a temporary array.
    for pass in 0..<2 {
        let kind = pass == 0 ? volume : mute
        if locked && kind != method { continue }
        for c in saved where c.kind == kind {
            guard let now = current.first(where: { $0.kind == kind && $0.channel == c.channel }) else {
                writes.removeAll(keepingCapacity: true)
                return false
            }
            let target: Float = locked ? (kind == mute ? 1 : 0) : c.value
            if abs(now.value - target) > 0.00001 {
                if writes.capacity < saved.count { writes.reserveCapacity(saved.count) }
                writes.append(Control(kind: kind, channel: c.channel, value: target))
            }
        }
    }
    return true
}

func changes(_ saved: Snapshot, _ current: [Control], _ locked: Bool) -> [Control]? {
    var writes = [Control]()
    return fillWrites(saved.controls, saved.method, current, locked, &writes) ? writes : nil
}
