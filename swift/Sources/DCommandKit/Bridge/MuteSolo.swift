/// Mute/solo bookkeeping for every track in the session (on screen or not), keyed by EuControl object id: track
/// numbers change whenever a track is inserted or moved (dump 66), object ids last the whole connection.
/// EuControl reports solo-implied mutes as plain mute=1; the console flashes those, so a mute counts as explicit when
/// no solo is active or when the console's mute switch was pressed just before (explicitMuteWindowS).
public struct MuteSolo: Sendable {
    public private(set) var muted = Set<UInt32>(), soloed = Set<UInt32>(), explicitMutes = Set<UInt32>()
    var mutePressedAt: [UInt32: Double] = [:]

    public mutating func mutePressed(_ obj: UInt32, at now: Double = monotonic()) { mutePressedAt[obj] = now }

    public mutating func updateMute(_ obj: UInt32, _ isMuted: Bool, at now: Double = monotonic()) {
        let pressed = now - (mutePressedAt[obj] ?? -.infinity) < explicitMuteWindowS
        if isMuted { muted.insert(obj) } else { muted.remove(obj) }
        if soloed.isEmpty || pressed {                                 // no solo active, or the user pressed it
            if isMuted { explicitMutes.insert(obj) } else { explicitMutes.remove(obj) }
        }
    }

    public mutating func updateSolo(_ obj: UInt32, _ isSoloed: Bool) {
        if isSoloed { soloed.insert(obj) } else { soloed.remove(obj) }
    }

    public mutating func forget(_ obj: UInt32) {
        for set in [\Self.muted, \.soloed, \.explicitMutes] { self[keyPath: set].remove(obj) }
        mutePressedAt[obj] = nil
    }

    public func muteLED(_ obj: UInt32, blinkOn: Bool) -> Int {
        guard muted.contains(obj) else { return ledOff }
        let implied = !soloed.isEmpty && !explicitMutes.contains(obj)
        return !implied || blinkOn ? ledOn : ledOff
    }
}
