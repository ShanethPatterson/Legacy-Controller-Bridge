import Foundation

/// D-Command session: discover units, claim (0xE2), reliable data with acks, keepalive, release (0xE3).
/// Sequence rules (docs/protocol-dcommand.md "Claim handshake"): claim uses seq 1, data starts at 2 and advances by
/// max(record count, 1); meters (type 0x02) have their own seq and are never acked.

public struct TimeoutError: Error, CustomStringConvertible {
    public let description: String
}

public final class Unit {
    public let mac: Bytes, name: String
    var seq = firstDataSeq, meterSeq: UInt32 = 1
    var lastSent = 0.0, repaintAt = 0.0, metersSentAt = 0.0
    var acked = Set<UInt32>()
    public internal(set) var claimed = false
    public var state = UnitState()

    init(mac: Bytes, name: String) { (self.mac, self.name) = (mac, name) }
}

private let announceTypes: Set<UInt8> = [typeAnnounceUnclaimed, typeAnnounceClaimed]

public final class Console {
    public var io: FrameIO
    public private(set) var units: [String: Unit] = [:]
    public var events: [Message] = []                    // unit -> host input messages, already acked

    public init(io: FrameIO) { self.io = io }

    private func send(to mac: Bytes, _ payload: Bytes) throws { try io.send(frame(dst: mac, src: io.mac, payload: payload)) }

    /// Receive for up to `timeout` s: learn units, record acks, ack and queue input.
    public func pump(_ timeout: Double) throws {
        for raw in try io.recv(timeout: timeout) {
            guard let msg = decode(raw) else { continue }
            if announceTypes.contains(msg.type) && msg.body.count > announceNameOffset {
                let name = latin1String(Array(msg.body[announceNameOffset...].prefix { $0 != 0 }))
                    .trimmingCharacters(in: .whitespaces)
                let unit = units[name] ?? Unit(mac: msg.src, name: name)
                units[name] = unit
                if unit.claimed && msg.type == typeAnnounceUnclaimed {
                    Log.write(.warning, "dcmd", "\(name) dropped the claim (power blip or timeout)")
                    unit.claimed = false
                }
            } else if msg.dst != io.mac {
                continue
            } else if msg.type == typeAck {
                units.values.filter { $0.mac == msg.src }.forEach { $0.acked.insert(msg.ack) }
            } else if msg.type == typeData {
                try send(to: msg.src, encode(typeAck, seq: 0, ack: msg.seq))
                events.append(msg)
            }
        }
    }

    private func reliable(_ unit: Unit, _ payload: Bytes, seq: UInt32) throws {
        for attempt in 1...maxRetries {
            try send(to: unit.mac, payload)
            let deadline = monotonic() + ackTimeoutS
            while monotonic() < deadline {
                try pump(ackTimeoutS / 5)
                if unit.acked.remove(seq) != nil {
                    unit.lastSent = monotonic()
                    return
                }
            }
            Log.write(.warning, "dcmd", "\(unit.name): no ack for seq \(seq) (attempt \(attempt))")
        }
        throw TimeoutError(description: "\(unit.name): seq \(seq) never acked")
    }

    public func claim(_ unit: Unit) throws {
        try send(to: broadcastMAC, encode(typeDiscover, seq: 1))
        try reliable(unit, encode(typeClaim, seq: 1), seq: 1)
        unit.seq = firstDataSeq
        unit.claimed = true
        Log.write(.info, "dcmd", "claimed \(unit.name)")
    }

    public func send(_ unit: Unit, _ recs: [Bytes]) throws {
        let groups = batch(recs, maxMessageLen: maxMessageLen)
        for group in groups.isEmpty ? [[]] : groups {                 // [[]] = keepalive
            let seq = unit.seq
            try reliable(unit, encode(typeData, seq: seq, body: group.flatMap { $0 }, count: UInt8(group.count)), seq: seq)
            unit.seq += UInt32(max(group.count, 1))
        }
    }

    /// Push the unit's pending state changes and its meter frame; reclaim + repaint if it dropped.
    public func sync(_ unit: Unit) throws {
        if !unit.claimed {
            try claim(unit)
            unit.state.pending = unit.state.redraw()
            unit.repaintAt = monotonic() + repaintAfterClaimS
        } else if unit.repaintAt > 0 && monotonic() >= unit.repaintAt {
            unit.repaintAt = 0
            unit.state.pending = unit.state.redraw()
        }
        let recs = unit.state.takePending()
        if !recs.isEmpty { try send(unit, recs) }
        let now = monotonic()
        if unit.state.metersDirty && now - unit.metersSentAt >= meterSendIntervalS {
            try send(to: unit.mac, encode(typeMeter, seq: unit.meterSeq, body: unit.state.meterFrameBody(), count: 1))
            unit.meterSeq += 1
            (unit.state.metersDirty, unit.metersSentAt) = (false, now)
        }
    }

    public func keepaliveDue() throws {
        for unit in units.values where unit.claimed && monotonic() - unit.lastSent >= keepaliveIntervalS {
            do { try send(unit, []) } catch is TimeoutError {
                Log.write(.warning, "dcmd", "\(unit.name): keepalive not acked; will reclaim")
                unit.claimed = false
            }
        }
    }

    /// Best effort: a unit that has gone silent will drop the claim on its own (~30–45 s).
    public func release(_ unit: Unit) {
        let seq = unit.seq
        unit.claimed = false
        do {
            try reliable(unit, encode(typeRelease, seq: seq), seq: seq)
            Log.write(.info, "dcmd", "released \(unit.name)")
        } catch {
            Log.write(.error, "dcmd", "\(unit.name): release not acked; unit may be offline")
        }
    }
}
