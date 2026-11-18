/// EUCON stream framing (docs/protocol-eucon.md "Framing"): no envelope; the lead byte decides the size.
/// Verified to frame every byte of all captured iPad sessions (E1–E10).

private let fixedLen: [UInt8: Int] = [0x00: 8, 0x03: 4, 0x04: 4, 0x0C: 4, 0x23: 4, 0x0A: 80, 0x82: 16, 0x83: 12,
                                      0x8D: 20, 0x90: 52, 0x93: 12, 0x99: 12]   // 0x99: bytes 8-11 are not a length
private let lenField: [UInt8: Int] = [   // u32 BE total size at this offset
    0x80: 4, 0x84: 4, 0x88: 4, 0x89: 4, 0x87: 4, 0x8A: 4, 0x8B: 4, 0x8C: 4, 0x95: 4, 0x9A: 4, 0x9B: 4, 0x9C: 4,
    0x9E: 4, 0x9F: 4, 0x0B: 4, 0x0D: 4, 0x86: 12, 0x8E: 16, 0x8F: 20,
]
private let headerPlusLen: [UInt8: (header: Int, lenOffset: Int)] = [0x96: (16, 12)]
private let minMessageLen = 4

/// Size of the message at data[i]; nil if the lead is unknown or the message is incomplete.
public func messageLength(_ data: Bytes, _ i: Int) -> Int? {
    let lead = data[i]
    let n: Int
    if let fixed = fixedLen[lead] {
        n = fixed
    } else if let off = lenField[lead], i + off + 4 <= data.count {
        n = Int(data.u32(at: i + off))
    } else if let h = headerPlusLen[lead], i + h.header <= data.count {
        n = h.header + Int(data.u32(at: i + h.lenOffset))
    } else {
        return nil
    }
    return n >= minMessageLen && i + n <= data.count ? n : nil
}

/// (offset, message) until the end or the first unframeable/incomplete message.
public func messages(_ data: Bytes, from start: Int = 0) -> [(offset: Int, message: Bytes)] {
    var out: [(Int, Bytes)] = [], i = start
    while i < data.count, let n = messageLength(data, i) {
        out.append((i, Bytes(data[i..<i + n])))
        i += n
    }
    return out
}

public func isKnownLead(_ lead: UInt8) -> Bool { fixedLen[lead] != nil || lenField[lead] != nil || headerPlusLen[lead] != nil }
