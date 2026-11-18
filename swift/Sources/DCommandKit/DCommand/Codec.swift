/// D-Command message encode/decode (docs/protocol-dcommand.md: header, records, meters).

public struct Message: Equatable, Sendable {
    public let src: Bytes, dst: Bytes, seq: UInt32, ack: UInt32, type: UInt8, count: UInt8, body: Bytes
}

private let ethHeaderLen = 14

public func encode(_ type: UInt8, seq: UInt32, body: Bytes = [], count: UInt8 = 0, ack: UInt32 = 0) -> Bytes {
    var out = Bytes()
    out.append(u16: UInt16(headerLen + body.count))
    out.append(u16: UInt16(body.reduce(0) { $0 + Int($1) } & 0xFFFF))
    out.append(u32: seq)
    out.append(u32: ack)
    out.append(u16: 0)
    out += [type, count]
    return out + body
}

public func frame(dst: Bytes, src: Bytes, payload: Bytes) -> Bytes {
    var out = dst + src
    out.append(u16: ethertypeDCmd)
    return out + payload                         // the NIC pads to 60 bytes
}

/// Parse an Ethernet frame; nil if it isn't a valid D-Command message.
public func decode(_ raw: Bytes) -> Message? {
    guard raw.count >= ethHeaderLen + headerLen, raw.u16(at: 12) == ethertypeDCmd else { return nil }
    let payload = Bytes(raw[ethHeaderLen...])
    let length = Int(payload.u16(at: 0)), checksum = Int(payload.u16(at: 2))
    let body = payload.slice(headerLen, length)
    guard length <= payload.count, body.reduce(0, { $0 + Int($1) }) & 0xFFFF == checksum else { return nil }
    return Message(src: Bytes(raw[6..<12]), dst: Bytes(raw[0..<6]), seq: payload.u32(at: 4), ack: payload.u32(at: 8),
                   type: payload[14], count: payload[15], body: body)
}

public func records(_ body: Bytes) -> [Bytes] {
    var out: [Bytes] = [], i = 0
    while i + 2 <= body.count, body[i + 1] >= 2 {
        out.append(body.slice(i, i + Int(body[i + 1])))
        i += Int(body[i + 1])
    }
    return out
}

public func record(_ kind: UInt8, _ a: UInt8, _ b: UInt8, _ value: Bytes) -> Bytes { [kind, UInt8(4 + value.count), a, b] + value }

/// value: 0 off, 1 on (2 = what PT wrote; solid on hardware).
public func led(_ a: UInt8, _ b: UInt8, _ value: Int) -> Bytes { record(kindSwitch, a, b, [UInt8(value)]) }

public func text(_ a: UInt8, _ b: UInt8, _ s: String) -> Bytes {
    let cell = latin1(String(s.prefix(textCellChars))).prefix(textCellChars)
    return record(kindText, a, b, [textFlagOn] + cell + Bytes(repeating: 0x20, count: textCellChars - cell.count))
}

/// Counter text such as "1:06.313" or "38| 2| 262", right-aligned; separators become dots.
public func counter(_ text: String) -> Bytes {
    var glyphs: Bytes = [], dots = 0
    for ch in text.reversed() {
        if let glyph = sevenSegment[ch] {
            glyphs.append(glyph)
        } else if counterSeparators.contains(ch), !glyphs.isEmpty {
            dots |= 1 << (counterDigits - 1 - glyphs.count)      // dot bits count from the left; right of a digit
        }
    }
    glyphs = Array((glyphs + Bytes(repeating: 0, count: counterDigits)).prefix(counterDigits))
    return record(kindSegments, counterAddr.0, counterAddr.1, [UInt8(dots & 0xFF)] + glyphs)
}

public func eqMeter(_ bits: UInt32) -> Bytes {
    record(kindEQMeter, eqSection, sectionMeterAddr, [UInt8(bits & 0xFF), UInt8(bits & 0xFF)])   // PT sent both equal
}

public func dynMeter(_ word: UInt32) -> Bytes {
    var value = Bytes()
    value.append(u32: word)
    return record(kindDYNMeter, dynSection, sectionMeterAddr, value)
}

/// LED ring at a/b with one LED lit (u32 one-hot), or all off for nil.
public func ring(_ a: UInt8, _ b: UInt8, _ led: Int?) -> Bytes {
    var value = Bytes()
    value.append(u32: led.map { 1 << UInt32($0) } ?? 0)
    return record(kindRing, a, b, value)
}

/// Motor target, 10-bit position (0..1023) split as lo 2 bits / hi 8 bits.
public func motor(_ strip: Int, _ position: Int) -> Bytes {
    record(kindFaderMotor, UInt8(strip), 0, [UInt8(position & 0x3), UInt8(position >> 2)])
}

public typealias MeterWords = (UInt32, UInt32, UInt32, UInt32)   // left bar, left peak, right bar, right peak

/// slots: strip -> (left bar, left peak, right bar, right peak) bitmasks.
public func meterBody(_ slots: [Int: MeterWords]) -> Bytes {
    var body = meterHeader + Bytes(repeating: 0, count: meterStrips * meterSlotLen)
    for (strip, w) in slots {
        var slot = Bytes()
        for word in [w.0, w.1, w.2, w.3] { slot.append(u32: word) }
        let off = meterHeader.count + strip * meterSlotLen
        body.replaceSubrange(off..<off + meterSlotLen, with: slot)
    }
    return body
}

/// Split records into groups whose encoded message stays within maxMessageLen.
public func batch(_ recs: [Bytes], maxMessageLen: Int) -> [[Bytes]] {
    var groups: [[Bytes]] = [], current: [Bytes] = [], size = headerLen
    for r in recs {
        if !current.isEmpty && size + r.count > maxMessageLen {
            groups.append(current)
            (current, size) = ([], headerLen)
        }
        current.append(r)
        size += r.count
    }
    if !current.isEmpty { groups.append(current) }
    return groups
}
