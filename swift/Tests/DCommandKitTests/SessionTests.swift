import Foundation
import Testing
@testable import DCommandKit

/// A console unit on the wire: announces itself and acks every claim/data/release from the host.
final class FakeUnit: FrameIO, @unchecked Sendable {
    let mac = Bytes(hex: "02000000000a"), unitMAC = Bytes(hex: "00a07e000002")
    private let lock = NSLock()
    private var inbox: [Bytes] = []
    private(set) var received: [Message] = []

    init(name: String) {
        let body = Bytes(repeating: 0, count: announceNameOffset) + Array(name.utf8) + [0]
        inbox.append(frame(dst: broadcastMAC, src: unitMAC, payload: encode(typeAnnounceUnclaimed, seq: 0, body: body)))
    }

    func send(_ raw: Bytes) throws {
        guard let msg = decode(raw) else { return }
        lock.withLock {
            received.append(msg)
            if [typeClaim, typeData, typeRelease].contains(msg.type) {
                inbox.append(frame(dst: mac, src: unitMAC, payload: encode(typeAck, seq: 0, ack: msg.seq)))
            }
        }
    }

    func recv(timeout: Double) throws -> [Bytes] {
        let frames = lock.withLock { () -> [Bytes] in defer { inbox = [] }; return inbox }
        if frames.isEmpty { Thread.sleep(forTimeInterval: min(timeout, 0.002)) }
        return frames
    }

    func close() {}
    var dataBodies: [Bytes] { lock.withLock { received.filter { $0.type == typeData }.map(\.body) } }
}

@Suite struct Session {
    @Test func claimThenDataSequenceAdvancesByRecordCount() throws {
        let io = FakeUnit(name: "D-CMD-F")
        let console = Console(io: io)
        try console.pump(0.01)
        let unit = try #require(console.units["D-CMD-F"])
        try console.claim(unit)
        try console.send(unit, [led(0, 0x45, 1), led(0, 0x44, 1)])
        try console.send(unit, [])                                               // keepalive
        #expect(unit.claimed)
        #expect(io.received.filter { $0.type == typeData }.map(\.seq) == [2, 4])   // 2 records, then +2
    }

    @Test func workerPaintsAUnitFromItsState() async throws {
        let io = FakeUnit(name: "D-CMD-M")
        let worker = ConsoleWorker(units: ["D-CMD-M"], onEvent: { _ in }, makeIO: { io })
        worker.command("D-CMD-M") { $0.setLED(0x10, 0x2E, true) }
        worker.start()
        defer { worker.stop() }
        for _ in 0..<200 where !io.dataBodies.contains(led(0x10, 0x2E, 1)) { try await Task.sleep(for: .milliseconds(5)) }
        #expect(io.dataBodies.contains(led(0x10, 0x2E, 1)))
    }
}
