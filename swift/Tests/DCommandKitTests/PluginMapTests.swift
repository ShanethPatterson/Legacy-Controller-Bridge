// Parameter names as EuControl showed them on the Inserts page (I1, and the Swift live read L1, 2026-11-18).
import Testing
@testable import DCommandKit

@Suite struct PluginAutoMap {
    @Test func avidEQ3SevenBand() {
        let names = ["High Band Freq", "High Band Gain", "High-Mid Band Freq", "High-Mid Band Gain", "Low-Mid Band Freq",
                     "Low-Mid Band Gain", "Low Band Freq", "Low Band Gain", "Output Level", "Input Level", "Mid Band Freq"]
        let map = autoMap(names, section: .eq)
        #expect(map[KnobRole(band: "HF", "freq")] == "High Band Freq" && map[KnobRole(band: "HMF", "gain")] == "High-Mid Band Gain")
        #expect(map[KnobRole(band: "LMF", "freq")] == "Low-Mid Band Freq" && map[KnobRole(band: "LF", "gain")] == "Low Band Gain")
        #expect(map.count == 8)                                               // Output/Input/Mid left for the user
    }

    @Test func ivory5() {                                                     // the "weird EQ" EuControl leaves unmapped
        let names = ["Lo_gain", "MidLo_gain", "MidHi_gain", "Hi_gain", "Input_Trim", "Output", "Lo_Q", "MidLo_Q",
                     "MidHi_Q", "Hi_Q", "Lo_freq", "MidLo_freq", "MidHi_freq", "Hi_freq"]
        let map = autoMap(names, section: .eq)
        #expect(map[KnobRole(band: "LMF", "gain")] == "MidLo_gain" && map[KnobRole(band: "HMF", "q")] == "MidHi_Q")
        #expect(map[KnobRole(band: "LF", "freq")] == "Lo_freq" && map[KnobRole(band: "HF", "gain")] == "Hi_gain")
        #expect(map.count == 12)
    }

    @Test func dynamics() {                                                   // bx_console names (E9)
        let map = autoMap(["C Release Time", "C Attack Time", "C Ratio", "C Threshold", "Makeup"], section: .dynamics)
        #expect(map[KnobRole("threshold")] == "C Threshold" && map[KnobRole("attack")] == "C Attack Time"
                && map[KnobRole("gain")] == "Makeup")
    }

    @Test func fullWordBeatsAbbreviation() {                                  // Compassion (L1): AttType/RelType come first
        let names = ["RelType", "AttType", "Knee", "Gain", "Release", "Attack", "Ratio", "Threshold", "Output Trim"]
        let map = autoMap(names, section: .dynamics)
        #expect(map[KnobRole("attack")] == "Attack" && map[KnobRole("release")] == "Release" && map[KnobRole("gain")] == "Gain")
        #expect(map.count == 6)
    }
}
