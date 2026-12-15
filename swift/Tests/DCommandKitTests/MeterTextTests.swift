// Ported from tests/test_meters.py and tests/test_text.py.
import Testing
@testable import DCommandKit

private func segments(_ bits: UInt32) -> Int { (bits & 0x7FFF_FFFF).nonzeroBitCount }

@Suite struct Levels {
    @Test func measuredPoint() { #expect(segments(levelBits(171)) == 10) }   // sig gen -20 dB -> 10 segments (PT: 10)
    @Test func zeroDBFSFillsBelowClip() { #expect(levelBits(255) == 0x7FFF_FFFF) }
    @Test func silenceAndClip() {
        #expect(levelBits(0) == 0)
        #expect(levelBits(255, clip: true) == 0xFFFF_FFFF)
    }
    @Test func compactKeepsLevelGreenAndGRYellow() {
        #expect(32 - levelBits(0xFF, compact: true).leadingZeroBitCount == meterGreenSegments)
        #expect(levelBits(0xFF, clip: true, compact: true) >> UInt32(meterClipBit) == 1)
        let deepest = grBits(0, compact: true)                              // the most GR EuControl can report
        #expect(deepest.nonzeroBitCount == meterYellowSegments)
    }
}

@Suite struct GainReduction {
    @Test func drawsTopDown() {
        #expect(grBits(255) == 0)
        #expect(grBits(242) == 0x7000_0000)
        #expect(grBits(152) == 0x7FFF_FC00)                                // 20 dB: down to where -20 dBFS ends
        #expect(grBits(203) == 0x7FF8_0000)                                // 10 dB reads -10 on the printed scale
    }
}

@Suite struct SectionMeters {                                                // PT-driven capture 16:11-16:14
    @Test func outputMatchesProTools() {
        #expect(sectionOutputBits(171) == 0x03)
        #expect(sectionOutputBits(255) == 0x7F)
        #expect(sectionOutputBits(0) == 0)
    }
    @Test func gainReductionTopDown() {
        #expect(sectionGRBits(nil) == 0)
        #expect(sectionGRBits(255) == 0x8000_0000)
        #expect(sectionGRBits(255 - Int((18 * 5.15).rounded())) == 0xFE00_0000)
    }
}

@Suite struct Container {
    @Test func monoStereoAndGRRecords() {                                    // record shapes from bridge dump 13:40
        let msg = Bytes(hex: "9a01000000000000" + "10010000 00000007 0800300f fffff830 00ababab"
                        + "10020000 00000008 1000300f fffff830 005f7861 00668173"
                        + "10030000 10000007 18000001 80000000 00000098 000000e8 000000e8")
        #expect(parseContainer(msg) == [MeterSample(kind: .left, object: 7, value: 0xAB),
                                        MeterSample(kind: .left, object: 8, value: 0x5F),
                                        MeterSample(kind: .right, object: 8, value: 0x66),
                                        MeterSample(kind: .gr, object: 7, value: 152)])
    }
    @Test func clipFlagAndLevelFromLevelStream() {                           // E6: ch1 -20 dB -> 0x55 (x2 = 9a's 171); bit 7 = clip
        let msg = Bytes(hex: "95000000 00000014 00000002 55010000 d5020000")
        #expect(parseLevelStream(msg) == [MeterSample(kind: .clip, object: 1, value: 0), MeterSample(kind: .stream, object: 1, value: 0xAA),
                                          MeterSample(kind: .clip, object: 2, value: 1), MeterSample(kind: .stream, object: 2, value: 0xAA)])
    }
}

@Suite struct Names {
    @Test func matchesProToolsSamples() {                                    // S2: PT showed "Audi10" for "Audio10"
        #expect(abbreviate("Audio10") == "Audi10")
        #expect(abbreviate("Audio1") == "Audio1")
    }
    @Test func valuesKeepSignAndDecimalPoint() {
        let cases = ["+4.5 dB": "+4.5dB", "-12.3 dB": "-12.3", "1.0k Hz": "1.0kHz", "200.0 Hz": "200Hz",
                     "0.40 s": "0.40s", "5.0:1": "5.0:1", "-60.0 dB": "-60dB"]
        for (input, expected) in cases { #expect(fitValue(input) == expected, "\(input)") }
        #expect(fitValue("-123.45 dB").count <= 6)
    }
}

@Suite struct Taper {
    @Test func unityAndEnds() {
        #expect(dcmdToEucon(772) == 750 && euconToDcmd(750) == 772)
        #expect([0, 400, 772, 1023].map(dcmdToSend) == [0, 443, 751, 999])
        #expect([0, 751, 999].map(sendToDcmd) == [0, 772, 1023])
    }
}
