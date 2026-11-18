import Foundation

/// EUCON meter values -> D-Command meter bitmasks (docs/protocol-dcommand.md "Meters").

public enum MeterKind: Equatable, Sendable { case left, right, gr, clip }
public struct MeterSample: Equatable, Sendable {
    public let kind: MeterKind, object: UInt32, value: Int
}

private let grRecord: UInt8 = 0x03

/// Left/right level bytes and raw GR samples from a 9a 01 container; a right sample marks the track stereo.
public func parseContainer(_ msg: Bytes) -> [MeterSample] {
    var out: [MeterSample] = [], i = containerRecordsAt
    while i + 8 <= msg.count, msg[i] == meterRecordLead, let len = meterRecordLen[msg[i + 1]] {
        let kind = msg[i + 1], object = msg.u32(at: i + 4)
        if kind == grRecord, i + grValueAt + 4 <= msg.count {
            out.append(MeterSample(kind: .gr, object: object - grObjectBase, value: Int(msg.u32(at: i + grValueAt))))
        }
        for (channel, offset) in zip([MeterKind.left, .right], levelSampleOffsets[kind] ?? []) where i + offset < msg.count {
            out.append(MeterSample(kind: channel, object: object, value: Int(msg[i + offset])))
        }
        i += len
    }
    return out
}

/// Clip samples (value 0|1) from a 0x95 level stream message.
public func parseClips(_ msg: Bytes) -> [MeterSample] {
    let count = Int(msg.u32(at: levelCountOffset))
    let end = min(msg.count, levelEntriesOffset + count * levelEntryLen)
    return stride(from: levelEntriesOffset, to: end - 1, by: levelEntryLen).map {
        MeterSample(kind: .clip, object: UInt32(msg[$0 + 1]), value: msg[$0] & levelClipFlag != 0 ? 1 : 0)
    }
}

/// dBFS for a level byte; nil = silence.
public func levelDB(_ level: Int) -> Double? {
    guard level != 0 else { return nil }
    let (a, b) = levelByteAnchors
    return a.db + Double(level - a.byte) * (b.db - a.db) / Double(b.byte - a.byte)
}

private func pyRound(_ x: Double) -> Int { Int(x.rounded(.toNearestOrEven)) }

/// Thermometer bitmask for a level byte, plus the Clip LED; compact squeezes the scale into the green zone.
public func levelBits(_ level: Int, clip: Bool = false, compact: Bool = false) -> UInt32 {
    let clipBit: UInt32 = clip ? 1 << UInt32(meterClipBit) : 0
    guard let db = levelDB(level) else { return clipBit }
    var segments = db >= 0 ? meterSegmentAnchors.last!.segments : 0
    for (lo, hi) in zip(meterSegmentAnchors, meterSegmentAnchors.dropFirst()) where lo.db <= db && db <= hi.db {
        segments = pyRound(Double(lo.segments) + Double(hi.segments - lo.segments) * (db - lo.db) / (hi.db - lo.db))
        break
    }
    if compact { segments = pyRound(Double(segments * meterGreenSegments) / Double(meterClipBit)) }
    return thermometer(segments) | clipBit
}

/// EQ/DYN Output meter byte: one LED per panel mark the level is above (0 dBFS sine -> 7f, the 0 LED dark).
public func sectionOutputBits(_ level: Int) -> UInt32 {
    let lit = levelDB(level).map { db in sectionOutputScaleDB.filter { db > $0 }.count } ?? 0
    return thermometer(lit)
}

/// DYN Gain Reduction (top byte, drawn down from bit 31); nil = no dynamics plug-in, meter dark.
public func sectionGRBits(_ raw: Int?) -> UInt32 {
    guard let raw else { return 0 }
    let reduction = Double(max(0, grUnity - raw)) / grUnitsPerDB
    let lit = sectionGRScaleDB.filter { reduction >= $0 }.count
    return ((0xFF << UInt32(8 - lit)) & 0xFF) << UInt32(sectionGRShift)
}

/// Gain reduction drawn top-down from just below the Clip LED (manual p.130); compact: within the yellow zone.
public func grBits(_ raw: Int, compact: Bool = false) -> UInt32 {
    var leds = min(grTopBit + 1, pyRound(Double(max(0, grUnity - raw)) / grUnitsPerDB))
    if compact { leds = pyRound(Double(leds * meterYellowSegments) / Double(grTopBit + 1)) }
    return (0..<leds).reduce(0) { $0 | 1 << UInt32(grTopBit - $1) }
}

/// Bar bitmask with the lowest `segments` LEDs lit.
public func thermometer(_ segments: Int) -> UInt32 { segments >= 32 ? .max : (1 << UInt32(segments)) - 1 }
