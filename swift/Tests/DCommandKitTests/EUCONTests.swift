// Ported from tests/test_eucon.py: inline vectors from E1–E9.
import Testing
@testable import DCommandKit

private let fader = Bytes(hex: "82000003 00000001 00000009 000002fb")                     // E3: obj 1 fader = 763
private let connected = Bytes(hex: "80040000 00000015 00000009") + Array("Connected".utf8)  // E1
private let panText = Bytes(hex: "86000000 00000001 0000000b 0000001c 00000008") + Array("  1.3 dB".utf8)  // E4
private let bool = Bytes(hex: "96000000 00000005 00000011 00000001 01")                   // E3: header + 1 byte
private let heartbeat = Bytes(hex: "03000000")
private let counterMsg = Bytes(hex: "0c03a035")
private let focus = Bytes(hex: "9900ff05000501000000 0397")
private let x93 = Bytes(hex: "93000000 0005c900 00000002")
private let record8 = Bytes(hex: "0003110100000001")

@Suite struct Framing {
    @Test func sizes() {
        for msg in [fader, connected, panText, bool, heartbeat] { #expect(messageLength(msg, 0) == msg.count) }
    }
    @Test func backToBackStream() {
        #expect(messages(fader + connected + heartbeat + panText + bool).map(\.message) == [fader, connected, heartbeat, panText, bool])
    }
    @Test func correctedFixedSizes() {     // wrong sizes once caused 4-byte misalignments absorbed by 0x00 records
        #expect(messages(x93 + record8 + counterMsg + focus + record8 + fader).map(\.message)
                == [x93, record8, counterMsg, focus, record8, fader])
    }
    @Test func unknownLeadStopsWalk() { #expect(messages(fader + [0x7F, 0, 0, 0]).count == 1) }
}

@Suite struct BuiltHandshake {
    @Test func replyIs80BytesAndPersonalizes() {
        let reply = Handshake.reply(lmac: bridgeLMAC, ip: [192, 168, 1, 2])
        #expect(reply.count == 80 && reply.slice(16, 22) == bridgeLMAC && reply.slice(24, 28) == [192, 168, 1, 2])
        #expect(Handshake.initState.allSatisfy { $0.first == 0 && $0.count == 8 })
        #expect(surfaceName(bridgeLMAC) == "Avid Control-4401")
    }
}
