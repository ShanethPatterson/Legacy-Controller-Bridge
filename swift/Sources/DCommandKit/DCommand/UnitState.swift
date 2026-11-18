/// Desired console state per unit. Setters queue only real changes; redraw() rebuilds everything
/// (the console blanks displays/LEDs when a claim ends, so a reclaim must repaint).

public struct Address: Hashable, Sendable {
    public let a: UInt8, b: UInt8
    public init(_ a: UInt8, _ b: UInt8) { (self.a, self.b) = (a, b) }
}

/// What a unit shows, for the app's on-screen console (a copy, safe to hand across threads).
public struct UnitSnapshot: Equatable, Sendable {
    public var faders: [Int: Int] = [:], leds: [Address: Int] = [:], texts: [Address: String] = [:]
    public var meters: [Int: [UInt32]] = [:], rings: [Address: Int] = [:]
    public init() {}
}

public final class UnitState {
    public var snapshot: UnitSnapshot {
        var s = UnitSnapshot()
        (s.faders, s.leds, s.texts) = (faders, leds, texts)
        s.meters = meters.mapValues { [$0.0, $0.1, $0.2, $0.3] }
        s.rings = rings.compactMapValues { $0 }
        return s
    }

    public private(set) var faders: [Int: Int] = [:]
    public private(set) var leds: [Address: Int] = [:]          // 0 off, 1 on
    public private(set) var rings: [Address: Int?] = [:]
    public private(set) var texts: [Address: String] = [:]
    public private(set) var counter: String?
    public private(set) var sectionMeters: [UInt8: UInt32] = [:] // record kind -> last value
    public private(set) var meters: [Int: MeterWords] = [:]
    public var pending: [Bytes] = []
    public var metersDirty = false

    public init() {}

    public func setFader(_ strip: Int, _ position: Int) {
        if faders[strip] != position { faders[strip] = position; pending.append(motor(strip, position)) }
    }

    public func setLED(_ a: UInt8, _ b: UInt8, _ value: Int) {
        let key = Address(a, b)
        if leds[key] != value { leds[key] = value; pending.append(led(a, b, value)) }
    }

    public func setLED(_ a: UInt8, _ b: UInt8, _ on: Bool) { setLED(a, b, on ? 1 : 0) }

    public func setRing(_ a: UInt8, _ b: UInt8, _ bit: Int?) {
        let key = Address(a, b)
        if rings[key] != .some(bit) { rings[key] = .some(bit); pending.append(ring(a, b, bit)) }
    }

    public func setText(_ a: UInt8, _ b: UInt8, _ s: String) {
        let key = Address(a, b)
        if texts[key] != s { texts[key] = s; pending.append(text(a, b, s)) }
    }

    public func setCounter(_ s: String) {
        if s != counter { counter = s; pending.append(DCommandKit.counter(s)) }
    }

    public func setSectionMeters(eqBits: UInt32, dynWord: UInt32) {
        for (kind, value, rec) in [(kindEQMeter, eqBits, eqMeter(eqBits)), (kindDYNMeter, dynWord, dynMeter(dynWord))]
        where sectionMeters[kind] != value {
            sectionMeters[kind] = value
            pending.append(rec)
        }
    }

    public func setMeter(_ strip: Int, _ words: MeterWords) {
        if let old = meters[strip], old == words { return }      // meters go out as a whole frame, not as records
        meters[strip] = words
        metersDirty = true
    }

    public func takePending() -> [Bytes] {
        defer { pending = [] }
        return pending
    }

    /// Every known output, e.g. after a (re)claim. Clears the pending queue; the meter frame goes out again too.
    public func redraw() -> [Bytes] {
        pending = []
        metersDirty = true
        return faders.map { motor($0.key, $0.value) }
            + leds.map { led($0.key.a, $0.key.b, $0.value) }
            + rings.map { ring($0.key.a, $0.key.b, $0.value) }
            + texts.map { text($0.key.a, $0.key.b, $0.value) }
            + (counter.map { [DCommandKit.counter($0)] } ?? [])
            + sectionMeters.map { $0.key == kindEQMeter ? eqMeter($0.value) : dynMeter($0.value) }
    }

    public func meterFrameBody() -> Bytes { meterBody(meters) }
}
