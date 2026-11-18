import Foundation
import Testing
@testable import DCommandKit

/// A surface greeted and past the handshake, writing into `sent`.
private func connectedSurface() -> (EuconSurface, Box) {
    let surface = EuconSurface(), sent = Box()
    surface.write = { sent.messages.append($0) }
    surface.connect(localIP: [10, 0, 0, 2])
    surface.feed(Bytes(repeating: 0, count: 80).enumerated().map { $0.offset == 0 ? clientHelloLead : $0.element })
    return (surface, sent)
}

private final class Box { var messages: [Bytes] = [] }

private func text(_ object: UInt32, _ param: UInt32, _ s: String) -> Bytes {
    var msg: Bytes = [textLead, 0, 0, 4]
    for v in [object, param, UInt32(20 + s.utf8.count), UInt32(s.utf8.count)] { msg.append(u32: v) }
    return msg + Array(s.utf8)
}

@Suite struct Surface {
    @Test func handshakeThenSubscribesEachNewTrack() {
        let (surface, sent) = connectedSurface()
        #expect(sent.messages.first == Handshake.greeting && sent.messages[1].count == 80 && surface.ready)
        surface.feed(text(0x1A, paramTrackNumber, "1") + text(0x1A, paramTrackNumber, "1"))
        let subscribes = sent.messages.filter { $0.first == controlLead && $0.u32(at: 8) == paramTrackSubscribe }
        #expect(subscribes.count == 1 && surface.trackObjects == [1: 0x1A])
    }

    @Test func renumberDeleteAndClosedFolder() {           // dump 66, P1, I2
        let (surface, _) = connectedSurface()
        surface.feed(text(1, paramTrackNumber, "1") + text(2, paramTrackNumber, "2") + text(3, paramTrackNumber, "3"))
        surface.feed(text(2, paramTrackNumber, "3") + text(3, paramTrackNumber, "2"))     // moved
        #expect(surface.trackObjects == [1: 1, 2: 3, 3: 2])
        surface.feed(text(3, paramTrackNumber, ""))                                       // inside a closed folder
        #expect(surface.trackObjects == [1: 1, 3: 2])
        var list: Bytes = [trackListLead] + trackListKind
        for v: UInt32 in [24, 1, 1, 4, 1] { list.append(u32: v) }                         // only object 1 remains
        var removed: [UInt32] = []
        surface.onTracksRemoved = { removed = $0 }
        surface.feed(list)
        #expect(surface.trackObjects == [1: 1] && removed == [2])
    }

    @Test func softKeyLabelLightAndGridPage() {            // S1, S2 bytes
        let (surface, _) = connectedSurface()
        surface.feed(Bytes(hex: "80030b00000000100000000453617665") + Bytes(hex: "00030b0700000000")
                     + Bytes(hex: "00021a0000000000")
                     + Bytes(hex: "8f020500 00000000" + String(repeating: "00", count: 12) + "00000026 0000000a") + Array("CLIP\r\nGAIN".utf8)
                     + Bytes(hex: "8f020500 00000005" + String(repeating: "00", count: 12) + "00000026 00000004") + Array("MENU".utf8))
        #expect(surface.softkeys.find("save") == SoftKey(3, 0x0B) && surface.softkeys.lit("Save"))
        #expect(surface.softkeys.find("clip gain") == SoftKey(2, 5) && surface.softkeys.find("MENU") == nil)
    }
}

@Suite struct RecordedSession {
    static let dump = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../captures/run/dump66.bin").standardized

    /// The Python bridge's final track -> object map for the same recording (bridge/eucon/server.py).
    static let pythonMap: [Int: UInt32] = [1: 186, 2: 188, 3: 189, 4: 190, 5: 191, 6: 222, 7: 192, 8: 193, 9: 194,
        10: 195, 11: 197, 12: 196, 13: 223, 14: 198, 15: 199, 16: 200, 17: 187, 18: 201, 19: 202, 20: 203, 21: 204,
        22: 205, 23: 206, 24: 207, 25: 208, 26: 209, 27: 210, 28: 211, 29: 212, 30: 213, 31: 214, 32: 215, 33: 216,
        34: 217, 35: 218, 36: 219, 37: 220, 38: 221]

    @Test(.enabled(if: FileManager.default.fileExists(atPath: dump.path)))
    func endsWithTheSameTracksAsThePythonBridge() throws {   // inserts, moves, deletes over 73 MB (2026-11-17)
        let (surface, _) = connectedSurface()
        let data = Bytes(try Data(contentsOf: Self.dump))
        stride(from: 0, to: data.count, by: 65536).forEach { surface.feed(data.slice($0, $0 + 65536)) }
        #expect(surface.trackObjects == Self.pythonMap)
    }
}
