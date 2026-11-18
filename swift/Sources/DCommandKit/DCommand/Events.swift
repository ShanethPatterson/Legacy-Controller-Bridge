/// Typed console input events, decoded from unit -> host data records (docs/protocol-dcommand.md).

public enum Event: Equatable, Sendable {
    case fader(unit: String, strip: Int, position: Int)               // 0..1023
    /// Button press/release, or touch on a fader (b == faderTouchB) or touch-sensitive knob.
    case `switch`(unit: String, a: UInt8, b: UInt8, pressed: Bool)
    case encoder(unit: String, a: UInt8, b: UInt8, delta: Int)

    public var unit: String {
        switch self {
        case .fader(let unit, _, _), .switch(let unit, _, _, _), .encoder(let unit, _, _, _): unit
        }
    }
}

public func decodeEvents(unit: String, _ msg: Message) -> [Event] {
    records(msg.body).compactMap { r in
        switch (r[0], r.count) {
        case (kindFaderPos, faderRecordLen): .fader(unit: unit, strip: Int(r[2]), position: Int(r[5]) << 2 | Int(r[4]))
        case (kindSwitch, switchRecordLen): .switch(unit: unit, a: r[2], b: r[3], pressed: r[4] != 0)
        case (kindEncoder, encoderRecordLen): .encoder(unit: unit, a: r[2], b: r[3], delta: Int(r[4]) - encoderBias)
        default: nil
        }
    }
}

public func isKnob(_ a: UInt8, _ b: UInt8) -> Bool {
    (Int(a) < meterStrips && stripKnobRows.contains(b)) || sectionKnobs[a]?.contains(b) == true
}

public func isFaderTouch(_ event: Event) -> Bool {
    if case .switch(_, let a, let b, _) = event { return b == faderTouchB && Int(a) < meterStrips }
    return false
}

/// Touch sensor (fader or knob) rather than a button.
public func isTouch(_ event: Event) -> Bool {
    if case .switch(_, let a, let b, _) = event { return isFaderTouch(event) || isKnob(a, b) }
    return false
}
