/// Strip encoders (two touch-sensitive knobs per strip, rings, two 6-char displays) <-> EUCON track parameters.
/// Pan mode (the D-Command default): mono tracks pan on the lower knob; stereo tracks show left on the upper knob and
/// right on the lower. Commands follow the iPad: touch 46 + value 44 for left/mono (E5), touch 49 + value 47 for right
/// (I2); EuControl reports position 0..999 (44 / 47) and text (45 / 48).

private let textFor: [UInt32: UInt32] = [paramPan: paramPanText, paramPanRight: paramPanRightText]
private let touchFor: [UInt32: UInt32] = [paramPan: paramPanTouch, paramPanRight: paramPanRightTouch]

/// "-100" -> "<100", "35" -> "35>", "0" -> "<C>" (6-char cell).
func panLabel(_ text: String) -> String {
    guard let value = Double(text) else { return String(text.prefix(textCellChars)) }
    let v = Int(value)
    return v == 0 ? "<C>" : v < 0 ? "<\(-v)" : "\(v)>"
}

public final class StripEncoders {
    var sendControl: (UInt32, UInt32, Int32, Bytes) -> Void = { _, _, _, _ in }
    var command: (String, @escaping (UnitState) -> Void) -> Void = { _, _ in }
    var objectFor: (Strip) -> UInt32? = { _ in nil }
    var stripsFor: (UInt32) -> [Strip] = { _ in [] }
    var reserved: (Strip) -> Set<UInt8> = { _ in [] }   // rows another mode owns (Channel mode's upper knob)
    private var values: [ParamKey: Int] = [:]          // (object, param) -> position
    private var texts: [ParamKey: String] = [:]
    private var targets: [TargetKey: Int] = [:]        // a held knob -> its running target
    private struct ParamKey: Hashable { let object: UInt32, param: UInt32 }
    private struct TargetKey: Hashable { let strip: Strip, param: UInt32 }

    func clear() {
        values.removeAll()
        texts.removeAll()
        targets.removeAll()
    }

    /// Knob row -> pan param: mono = one pan on the lower knob; stereo = left upper, right lower (user's choice).
    func layout(_ obj: UInt32?) -> [UInt8: UInt32] {
        guard let obj, values[ParamKey(object: obj, param: paramPan)] != nil else { return [:] }
        return values[ParamKey(object: obj, param: paramPanRight)] != nil
            ? [stripKnobUpper: paramPan, stripKnobLower: paramPanRight] : [stripKnobLower: paramPan]
    }

    // MARK: EuControl -> console
    func onControl(_ obj: UInt32, _ param: UInt32, _ value: Int) {
        guard textFor[param] != nil else { return }
        values[ParamKey(object: obj, param: param)] = value
        for strip in stripsFor(obj) { paint(strip, obj) }
    }

    func onText(_ obj: UInt32, _ param: UInt32, _ text: String) {
        guard textFor.values.contains(param) else { return }
        texts[ParamKey(object: obj, param: param)] = text
        for strip in stripsFor(obj) { paint(strip, obj) }
    }

    func paint(_ strip: Strip, _ obj: UInt32?) {
        let layout = layout(obj)
        let cells = [stripKnobUpper, stripKnobLower].filter { !reserved(strip).contains($0) }.map { row -> (UInt8, Int?, String) in
            guard let param = layout[row], let obj else { return (row, nil, "") }
            let position = targets[TargetKey(strip: strip, param: param)] ?? values[ParamKey(object: obj, param: param)]
            let text = texts[ParamKey(object: obj, param: textFor[param]!)].map(panLabel) ?? ""   // follow the hand
            return (row, position.map(ringBit), text)
        }
        command(strip.unit) { st in
            for (row, bit, label) in cells {
                st.setRing(UInt8(strip.index), row, bit)
                st.setText(UInt8(strip.index), stripKnobCell[row]!, label)
            }
        }
    }

    // MARK: console -> EuControl
    private func panKnob(_ strip: Strip, _ row: UInt8) -> (UInt32, UInt32)? {
        guard let obj = objectFor(strip), let param = layout(obj)[row] else { return nil }
        return (obj, param)
    }

    func touch(_ strip: Strip, row: UInt8, pressed: Bool) {
        guard let (obj, param) = panKnob(strip, row) else { return }
        let key = TargetKey(strip: strip, param: param)
        targets[key] = pressed ? values[ParamKey(object: obj, param: param)] ?? panCenter : nil
        sendControl(obj, touchFor[param]!, pressed ? 1 : 0, controlFlagsZero)
    }

    func turn(_ strip: Strip, row: UInt8, delta: Int) {
        guard let (obj, param) = panKnob(strip, row) else { return }
        let key = TargetKey(strip: strip, param: param)
        let target = knobTarget(targets[key] ?? values[ParamKey(object: obj, param: param)] ?? panCenter, delta)
        targets[key] = target
        sendControl(obj, param, Int32(target), controlFlagsZero)
        paint(strip, obj)
    }
}
