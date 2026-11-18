// Ported from tests/test_dcmd.py: inline vectors from captures cited in docs/protocol-dcommand.md.
import Testing
@testable import DCommandKit

private let host = Bytes(hex: "02000000000a"), unit = Bytes(hex: "00a07e000002")

private func unitFrame(_ bodyHex: String, seq: UInt32 = 1) -> Bytes {
    let body = Bytes(hex: bodyHex)
    return frame(dst: host, src: unit, payload: encode(typeData, seq: seq, body: body, count: UInt8(records(body).count)))
}

@Suite struct Encode {
    @Test func claimMatchesCapture() { #expect(encode(typeClaim, seq: 1).hex == "0010000000000001000000000000e200") }   // S3
    @Test func keepaliveMatchesCapture() { #expect(encode(typeData, seq: 0x17AA).hex == "00100000000017aa0000000000000000") }  // S4

    @Test func blankMeterFrameChecksum() {                                    // S9: 276-byte frame, checksum 0x0087
        let msg = encode(typeMeter, seq: 1, body: meterBody([:]), count: 1)
        #expect(msg.count == 276 && msg.slice(2, 4).hex == "0087")
    }

    @Test func records() {
        #expect(motor(0, 772).hex == "0306000000c1")                          // S6 unity
        #expect(led(0, 0x45, 1).hex == "0005004501")                          // S8 mute LED
        #expect(text(0x1F, 0x20, "241025").hex == "050b1f2001323431303235")   // S1
        #expect(ring(0x1A, 0x29, 23).hex == "04081a2900800000")               // S2
    }

    @Test func counterMatchesProTools() {                                     // PT's own counter writes while playing
        #expect(counter("0:00.121").hex == "020d140014306d307e7e7e0000")
        #expect(counter("0:01.017").hex == "020d14001470307e307e7e0000")
        #expect(counter("11| 1| 000")[4] == 0x18)                             // dots after the bar and the beat
    }

    @Test func batchRespectsLimit() {
        let recs = (0..<60).map { text(UInt8($0 % 8), 7, "abcdef") }
        let groups = batch(recs, maxMessageLen: 300)
        #expect(groups.map(\.count).reduce(0, +) == 60)
        #expect(groups.allSatisfy { 16 + $0.map(\.count).reduce(0, +) <= 300 })
    }
}

@Suite struct Decode {
    @Test func rejectsBadChecksum() {
        var raw = unitFrame("0005004501")
        raw[raw.count - 1] ^= 1
        #expect(decode(raw) == nil)
    }

    @Test func inputEvents() {
        #expect(decodeEvents(unit: "F", decode(unitFrame("0106000003ff"))!) == [.fader(unit: "F", strip: 0, position: 1023)])
        #expect(decodeEvents(unit: "M", decode(unitFrame("02051a2941"))!) == [.encoder(unit: "M", a: 0x1A, b: 0x29, delta: 1)])
        #expect(decodeEvents(unit: "F", decode(unitFrame("0005004501"))!) == [.switch(unit: "F", a: 0, b: 0x45, pressed: true)])
    }

    @Test func touchClassification() {
        #expect(isTouch(.switch(unit: "F", a: 3, b: 0x00, pressed: true)))    // fader touch
        #expect(isTouch(.switch(unit: "F", a: 3, b: 0x0D, pressed: true)))    // strip knob touch
        #expect(isTouch(.switch(unit: "M", a: 0x1A, b: 0x29, pressed: true))) // EQ knob touch
        #expect(!isTouch(.switch(unit: "F", a: 0, b: 0x45, pressed: true)))   // mute button
    }
}

@Suite struct State {
    @Test func onlyChangesAreQueued() {
        let st = UnitState()
        st.setFader(0, 772)
        st.setFader(0, 772)
        st.setLED(0, 0x45, true)
        #expect(st.takePending().count == 2)
        st.setLED(0, 0x45, true)
        #expect(st.takePending().isEmpty)
    }

    @Test func redrawRepaintsEverything() {
        let st = UnitState()
        st.setText(0, 7, "Audio1")
        st.setRing(0, 0x0D, 24)
        _ = st.takePending()
        #expect(st.redraw().count == 2)
    }
}
