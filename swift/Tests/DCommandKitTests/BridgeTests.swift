// Ported from tests/test_bridge.py: the Bridge driven the way EuControl and the console would, checking what it sends
// to EuControl and what it lights. The behaviours were verified on the console (2026-11-16/17) or decoded from captures.
import Foundation
import Testing
@testable import DCommandKit

private let F = "D-CMD-F", M = "D-CMD-M"
private let tracks = 29
private let swiftOnlyCells = Set(softkeyDisplayBottom)    // features added after Python became the reference
private func obj(_ track: Int) -> UInt32 { UInt32(100 + track) }

/// Runs scheduled work when the test advances time.
final class ManualClock {
    private var now = 0.0, jobs: [(at: Double, id: Int, work: () -> Void)] = [], nextID = 0
    func schedule(_ delay: Double, _ work: @escaping () -> Void) -> () -> Void {
        nextID += 1
        let id = nextID
        jobs.append((now + delay, id, work))
        return { [weak self] in self?.jobs.removeAll { $0.id == id } }
    }
    func advance(_ seconds: Double) {
        let end = now + seconds
        while let next = jobs.filter({ $0.at <= end }).min(by: { $0.at < $1.at }) {
            jobs.removeAll { $0.id == next.id }
            now = next.at
            next.work()
        }
        now = end
    }
}

final class Harness {
    let clock = ManualClock()
    let surface = EuconSurface()
    var units: [String: UnitState] = [F: UnitState(), M: UnitState()]
    var sent: [Bytes] = []
    var bridge: Bridge!

    init(units unitNames: [String] = defaultUnits, profile: Profile = Profile(), trackCount: Int = tracks) {
        surface.write = { [unowned self] in sent.append($0) }
        bridge = Bridge(surface: surface, profile: profile, hardware: try! Hardware(units: unitNames),
                        schedule: { [unowned self] in clock.schedule($0, $1) },
                        worker: { [unowned self] unit, fn in fn(units[unit]!) })
        surface.connect(localIP: [10, 0, 0, 2])
        surface.feed([clientHelloLead] + Bytes(repeating: 0, count: 79))
        for t in 1...max(trackCount, 1) where trackCount > 0 { number(obj(t), t) }
        bridge.status = nil                                    // as if track data had arrived (tests/test_bridge.py)
        sent.removeAll()
    }

    func number(_ o: UInt32, _ track: Int?) { surface.feed(textMsg(o, paramTrackNumber, track.map(String.init) ?? "")) }
    func name(_ o: UInt32, _ s: String) { surface.feed(textMsg(o, paramTrackName, s)) }
    func eucon(_ o: UInt32, _ param: UInt32, _ value: Int32) { bridge.fromEucon(o, param, Int(value)) }

    func press(_ unit: String, _ a: UInt8, _ b: UInt8) {
        bridge.fromConsole(.switch(unit: unit, a: a, b: b, pressed: true))
        bridge.fromConsole(.switch(unit: unit, a: a, b: b, pressed: false))
    }

    /// (object, value) of every 0x82 the bridge sent for `param`.
    func controls(_ param: UInt32) -> [[UInt32]] {
        sent.filter { $0.first == controlLead && $0.count == 16 && $0.u32(at: 8) == param }.map { [$0.u32(at: 4), $0.u32(at: 12)] }
    }

    func led(_ unit: String, _ a: UInt8, _ b: UInt8) -> Int? { units[unit]!.leds[Address(a, b)] }
}

private func textMsg(_ o: UInt32, _ param: UInt32, _ s: String) -> Bytes {
    var msg: Bytes = [textLead, 0, 0, 4]
    for v in [o, param, UInt32(20 + s.utf8.count), UInt32(s.utf8.count)] { msg.append(u32: v) }
    return msg + Array(s.utf8)
}

@Suite struct Faders {
    @Test func euconFaderMovesMotorUnlessTouched() {
        let h = Harness()
        h.eucon(obj(1), paramFader, 750)
        #expect(h.units[F]!.faders[0] == 772)                              // EUCON unity -> D-Command unity
        h.bridge.fromConsole(.switch(unit: F, a: 0, b: faderTouchB, pressed: true))
        h.eucon(obj(1), paramFader, 0)
        #expect(h.units[F]!.faders[0] == 772)
    }

    @Test func consoleFaderSendsTouchAndValueAndKeepsItAfterRepaint() {
        let h = Harness()
        h.bridge.fromConsole(.switch(unit: F, a: 2, b: faderTouchB, pressed: true))
        h.bridge.fromConsole(.fader(unit: F, strip: 2, position: 500))
        h.bridge.fromConsole(.switch(unit: F, a: 2, b: faderTouchB, pressed: false))
        #expect(h.controls(paramFaderTouch).first == [obj(3), 1])
        h.bridge.paintAll()                                                // no EuControl echo arrived
        #expect(h.units[F]!.faders[2] == euconToDcmd(dcmdToEucon(500)))
    }
}

@Suite struct MutesAndSolos {
    @Test func soloImpliedMuteBlinksExplicitStays() {
        let h = Harness()
        h.bridge.mutes.mutePressed(obj(1), at: monotonic() + 1e9)         // track 1 mute was pressed: explicit
        h.eucon(obj(1), paramMute, 1)
        h.eucon(obj(2), paramSolo, 1)
        h.eucon(obj(3), paramMute, 1)                                      // implied by the solo
        h.bridge.blinkOn = false
        h.bridge.ledsAll()
        #expect(h.led(F, 2, switchMute) == 0 && h.led(F, 0, switchMute) == 1 && h.led(F, 1, switchSolo) == 1)
    }

    @Test func soloClearLEDAndUnsoloEverySoloedTrack() {
        let h = Harness()
        for t in [3, 28] { h.eucon(obj(t), paramSolo, 1) }
        #expect(h.led(M, soloClear.a, soloClear.b) == 1)
        h.press(M, soloClear.a, soloClear.b)
        #expect(h.controls(paramSolo).sorted { $0[0] < $1[0] } == [[obj(3), 1], [obj(28), 1]])
    }
}

@Suite struct Banking {
    @Test func bankRightClampsToTheLastFullBank() {
        let h = Harness()
        h.press(M, bankRight.a, bankRight.b)
        #expect(h.bridge.bankOffset == tracks - 24 && h.bridge.objectFor(Strip(F, 0)) == obj(tracks - 24 + 1))
    }

    @Test func rightJustifiedSmallSession() {
        var profile = Profile()
        profile.prefs.bankAlign = "right"
        let h = Harness(profile: profile, trackCount: 10)
        h.name(obj(1), "Kick")
        h.bridge.status = statusNoTracks
        h.bridge.refreshStatus()                               // track data arrives: the first bank, right-justified
        #expect(h.bridge.bankOffset == -14 && h.bridge.objectFor(Strip(F, 0)) == nil && h.bridge.objectFor(Strip(M, 7)) == obj(10))
    }
}

@Suite struct Renumbering {
    /// A track inserted at 6: EuControl re-sends the shifted tracks' numbers, then the new track's (dump 66).
    func insert(_ h: Harness, at: Int) {
        for t in stride(from: tracks, through: at, by: -1) { h.number(obj(t), t + 1) }
        h.number(999, at)
        h.clock.advance(renumberRepaintS * 2)
    }

    @Test func soloClearFollowsMovedTracksAndLEDsFollow() {
        let h = Harness()
        h.eucon(obj(10), paramSolo, 1)
        h.eucon(obj(12), paramMute, 1)
        h.name(obj(12), "Snare")
        insert(h, at: 6)
        #expect(h.surface.trackObjects[6] == 999 && h.surface.trackObjects[7] == obj(6) && h.surface.trackObjects.count == tracks + 1)
        #expect(h.led(F, 11, switchMute) == 0 && h.led(F, 12, switchMute) == 1 && h.units[F]!.texts[Address(12, nameCell)] == "Snare")
        h.press(M, soloClear.a, soloClear.b)
        #expect(h.controls(paramSolo) == [[obj(10), 1]])
    }

    @Test func closedFolderMembersLeaveTheirStripsButKeepTheirSolo() {
        let h = Harness()
        h.eucon(obj(tracks), paramSolo, 1)
        h.press(M, bankRight.a, bankRight.b)
        for t in [tracks - 1, tracks] { h.number(obj(t), nil) }
        h.clock.advance(1)
        #expect(!h.surface.trackObjects.values.contains(obj(tracks)) && h.bridge.bankOffset == tracks - 2 - 24)
        h.press(M, soloClear.a, soloClear.b)
        #expect(h.controls(paramSolo) == [[obj(tracks), 1]])
    }
}

@Suite struct Units {
    @Test func mainUnitAlone() throws {
        let h = Harness(units: [M])
        #expect(h.bridge.objectFor(Strip(M, 0)) == obj(1) && h.bridge.stripsFor(obj(9)).isEmpty)
        h.press(M, bankRight.a, bankRight.b)
        #expect(h.bridge.objectFor(Strip(M, 0)) == obj(9))
    }

    @Test func faderModuleAloneIgnoresMainControls() {
        let h = Harness(units: [F])
        h.eucon(obj(3), paramSolo, 1)
        #expect(h.led(M, soloClear.a, soloClear.b) == nil && h.bridge.stripsFor(obj(16)) == [Strip(F, 15)])
        #expect(throws: ConfigError.self) { try Hardware(units: ["D-CTRL-X"]) }
        #expect(throws: ConfigError.self) { try Hardware(units: [F, F]) }
    }
}

@Suite struct GestureSwitches {
    static let play = Address(0x18, 0x06)
    func harness(instant: Bool = false) -> Harness {
        var profile = Profile()
        profile.main[Self.play] = SwitchBinding([.press: .transport(transportPlay), .double: .transport(transportStop),
                                           .hold: .transport(transportLoop)], instant: instant)
        return Harness(profile: profile)
    }
    func transports(_ h: Harness) -> [UInt8] { h.sent.filter { $0.first == transportLead && $0[1] == transportKind }.map { $0[2] } }

    @Test func singleFiresAfterTheDoubleWindow() {
        let h = harness()
        h.press(M, Self.play.a, Self.play.b)
        #expect(transports(h).isEmpty)
        h.clock.advance(doublePressS + 0.01)
        #expect(transports(h) == [transportPlay])
    }

    @Test func doubleAndInstant() {
        let h = harness()
        h.press(M, Self.play.a, Self.play.b)
        h.press(M, Self.play.a, Self.play.b)
        h.clock.advance(1)
        #expect(transports(h) == [transportStop])
        let i = harness(instant: true)
        i.press(M, Self.play.a, Self.play.b)
        #expect(transports(i) == [transportPlay])                          // no wait for the double window
        i.press(M, Self.play.a, Self.play.b)
        #expect(transports(i) == [transportPlay, transportStop])
    }

    @Test func holdFiresOnceAndReleaseAddsNothing() {
        let h = harness()
        h.bridge.fromConsole(.switch(unit: M, a: Self.play.a, b: Self.play.b, pressed: true))
        h.clock.advance(holdS + 0.01)
        h.bridge.fromConsole(.switch(unit: M, a: Self.play.a, b: Self.play.b, pressed: false))
        h.clock.advance(1)
        #expect(transports(h) == [transportLoop])
    }
}

@Suite struct StripTemplate {
    @Test func remappedSwitchAndItsLight() {
        var profile = Profile()
        profile.strip = [switchSelect: SwitchBinding([.press: .track(.mute)])]
        let h = Harness(profile: profile)
        h.press(F, 0, switchSelect)
        #expect(h.controls(paramMute) == [[obj(1), 1]])
        h.eucon(obj(1), paramMute, 1)
        #expect(h.led(F, 0, switchSelect) == 1)
    }

    @Test func automationCyclesAndShiftGoesBack() {
        #expect(Bridge.nextAuto(autoRead) == autoTouch && Bridge.nextAuto(autoOff) == autoRead)
        #expect(Bridge.nextAuto(autoRead, backward: true) == autoOff && Bridge.nextAuto(autoWrite | autoTrimBit) == autoOff | autoTrimBit)
    }
}

@Suite struct SendsAndFolders {
    @Test func trackSendsOnTheLastEightFadersAndBack() {
        let h = Harness()
        h.press(F, 3, switchSends)
        h.press(F, 3, switchSends)                                         // instant double press: track 4's sends
        h.clock.advance(1)
        #expect(h.bridge.sendsObj == obj(4) && h.controls(paramSelect) == [[obj(4), 0]])
        #expect(customFaderLEDs.allSatisfy { h.led(M, $0.a, $0.b) == 1 })
        h.bridge.sections.onLabel(labelSubName, knobGroup, 0, "a PRINT")
        h.bridge.sections.onKnob(knobKindPosition, knobGroup, 0, 751)
        #expect(h.units[M]!.texts[Address(0, nameCell)] == "aPRINT" && h.units[M]!.faders[0] == 772)
        h.bridge.fromConsole(.fader(unit: M, strip: 0, position: 0))
        #expect(h.sent.contains(knobMsg(knobKindValue, knobGroup, 0, 0)) && h.controls(paramFader).isEmpty)
        h.press(M, 0, switchSends)
        h.press(M, 0, switchSends)                                         // from any strip: back to tracks
        #expect(h.bridge.sendsObj == nil && h.bridge.objectFor(Strip(M, 0)) == obj(17))
    }

    @Test func folderSpillAndBack() {
        let h = Harness()
        h.eucon(obj(10), paramFolderOpen, 1)
        for t in [11, 12] { h.eucon(obj(t), paramFolderMember, 2) }
        h.press(F, 9, switchSelect)
        h.press(F, 9, switchSelect)
        #expect((4...7).map { h.bridge.objectFor(Strip(M, $0)) } == [nil, obj(10), obj(11), obj(12)])
        h.clock.advance(1)
        h.press(M, 0, switchSelect)
        h.press(M, 0, switchSelect)
        #expect(h.bridge.objectFor(Strip(F, 9)) == obj(10))
    }

    @Test func spillStopsAtTheFirstTopLevelTrack() {                     // every track carries p81: 1 = top level
        let h = Harness()
        for t in 1...tracks { h.eucon(obj(t), paramFolderMember, folderTopLevel) }
        h.eucon(obj(10), paramFolderOpen, 1)
        for t in [11, 12] { h.eucon(obj(t), paramFolderMember, 2) }
        h.press(F, 9, switchSelect)
        h.press(F, 9, switchSelect)
        #expect((4...7).map { h.bridge.objectFor(Strip(M, $0)) } == [nil, obj(10), obj(11), obj(12)])
    }

    @Test func aFolderTheSpillOpenedClosesOnReturn() {
        let h = Harness()
        h.press(F, 9, switchSelect)
        h.press(F, 9, switchSelect)                                        // closed folder: the spill opens it
        #expect(h.controls(paramFolderOpen) == [[obj(10), 1]])
        for t in [11, 12] { h.eucon(obj(t), paramFolderMember, 2) }
        h.clock.advance(1)
        h.press(M, 0, switchSelect)
        h.press(M, 0, switchSelect)
        #expect(h.controls(paramFolderOpen) == [[obj(10), 1], [obj(10), 1]])   // a second tap closes it
    }
}

@Suite struct SoftKeysByLabel {
    @Test func pressFollowsTheLabelAndTheLEDItsLight() {
        let save = Address(0x1E, 0x05)                                     // a default binding
        let h = Harness()
        h.surface.feed(Bytes(hex: "80030b00000000100000000453617665") + Bytes(hex: "00030b0700000000"))   // S1
        #expect(h.led(M, save.a, save.b) == 1)
        h.press(M, save.a, save.b)
        #expect(h.sent.filter { $0.first == softkeyLead && $0[1] == 3 }.map { $0[2] } == [0x0B, 0x0B])
    }

    @Test func escPressesEuControlsCancel() {                              // manual p.46: Esc cancels dialogs
        let h = Harness()
        h.surface.feed(Bytes(hex: "80030a00000000120000000643616e63656c"))  // bank 03 key 0a "Cancel"
        h.press(M, escape.a, escape.b)
        #expect(h.sent.filter { $0.first == softkeyLead && $0[1] == 3 }.map { $0[2] } == [0x0A, 0x0A])
    }
}

@Suite struct MetersAndPan {
    @Test func stereoLRWithGROverlaid() {
        var profile = Profile()
        profile.prefs.meterStereo = "lr_gr"
        let h = Harness(profile: profile)
        let grRaw = grUnity - Int(6 * grUnitsPerDB)
        for (kind, value) in [(MeterKind.left, 0x60), (.right, 0x50), (.gr, grRaw)] {
            h.bridge.meterFromEucon(MeterSample(kind: kind, object: obj(1), value: value))
        }
        let words = h.units[F]!.meters[0]!, gr = grBits(grRaw)
        #expect(words.0 & gr == gr && words.2 & gr == gr && words.0 & ~gr == levelBits(0x60) && words.2 & ~gr == levelBits(0x50))
    }

    @Test func stereoRightPanOnTheLowerKnob() {
        let h = Harness()
        h.eucon(obj(2), paramPan, 0)
        h.eucon(obj(2), paramPanRight, 999)
        #expect(h.units[F]!.rings[Address(1, stripKnobUpper)] == .some(31) && h.units[F]!.rings[Address(1, stripKnobLower)] == .some(17))
        h.bridge.fromConsole(.switch(unit: F, a: 1, b: stripKnobLower, pressed: true))
        h.bridge.fromConsole(.encoder(unit: F, a: 1, b: stripKnobLower, delta: -3))
        #expect(h.controls(paramPanRightTouch) == [[obj(2), 1]] && h.controls(paramPanRight) == [[obj(2), UInt32(999 - 6 * 3 * 3)]])
        #expect(h.controls(paramPan).isEmpty)
    }
}

/// The whole 2026-11-17 session (inserts, moves, deletes, meters) replayed through the Swift and the Python bridge
/// must leave the console in the same state. The Python side: /tmp/state_dump.py -> captures/run/dump66.state.json.
@Suite struct ParityWithPython {
    static let run = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../captures/run").standardized
    static let dump = run.appendingPathComponent("dump66.bin"), state = run.appendingPathComponent("dump66.state.json")

    @Test(.enabled(if: FileManager.default.fileExists(atPath: state.path) && FileManager.default.fileExists(atPath: dump.path)))
    func finalConsoleStateMatches() throws {
        let h = Harness(trackCount: 0)
        let data = Bytes(try Data(contentsOf: Self.dump))
        stride(from: 0, to: data.count, by: 65536).forEach { h.surface.feed(data.slice($0, $0 + 65536)) }
        h.clock.advance(1)
        h.bridge.paintAll()
        let python = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.state)) as! [String: [String: [String: Any]]]
        func key(_ a: Address) -> String { String(format: "%02x/%02x", a.a, a.b) }
        for unit in [F, M] {
            let st = h.units[unit]!, py = python[unit]!
            #expect(Dictionary(uniqueKeysWithValues: st.faders.map { (String($0.key), $0.value) }) == py["faders"] as! [String: Int], "\(unit) faders")
            let pyLEDs = py["leds"] as! [String: Int]                       // Swift-only LEDs (Do To, Record…) aside
            let leds = st.leds.filter { pyLEDs[key($0.key)] != nil }
            #expect(Dictionary(uniqueKeysWithValues: leds.map { (key($0.key), $0.value) }) == pyLEDs, "\(unit) leds")
            let texts = st.texts.filter { !swiftOnlyCells.contains($0.key) }              // Python froze before these
            #expect(Dictionary(uniqueKeysWithValues: texts.map { (key($0.key), $0.value) }) == py["texts"] as! [String: String], "\(unit) texts")
            let meters = Dictionary(uniqueKeysWithValues: st.meters.map { (String($0.key), [$0.value.0, 0, $0.value.2, 0].map(Int.init)) })   // peak hold: Swift only
            #expect(meters == py["meters"] as! [String: [Int]], "\(unit) meters")
        }
    }
}

@Suite struct FaderLayouts {
    func harness(_ layoutTracks: [String?]) -> Harness {
        var profile = Profile()
        profile.layouts = [FaderLayout(name: "Drums + Vox", tracks: layoutTracks)]
        profile.main[Address(0x10, 0x36)] = SwitchBinding([.press: .layout(1), .hold: .layoutStore(2)])
        let h = Harness(profile: profile)
        for t in 1...tracks { h.name(obj(t), "T\(t)") }
        return h
    }

    @Test func recallByNameWithBlanksPagesAndToggleBack() {
        let h = harness(["T5", nil, "T3", "missing"] + Array(repeating: nil, count: 20) + ["T29"])
        h.press(M, 0x10, 0x36)
        h.clock.advance(1)                                                 // hold window: a short press is the press
        #expect([0, 1, 2, 3].map { h.bridge.objectFor(Strip(F, $0)) } == [obj(5), nil, obj(3), nil])
        #expect(h.led(M, 0x10, 0x36) == 1 && h.units[F]!.texts[Address(0, nameCell)] == "T5")
        h.press(M, bankRight.a, bankRight.b)                               // page 2 of the layout
        #expect(h.bridge.objectFor(Strip(F, 0)) == obj(29) && h.bridge.objectFor(Strip(F, 1)) == nil)
        h.press(M, 0x10, 0x36)
        h.clock.advance(1)
        #expect(h.bridge.objectFor(Strip(F, 0)) == obj(1) && h.led(M, 0x10, 0x36) == 0)   // back to banked tracks
        h.bridge.status = statusNoTracks
        h.bridge.status = nil
        h.surface.disconnect()
        h.bridge.refreshStatus()                                          // idle: every Custom Fader LED lit
        #expect(customFaderLEDs.allSatisfy { h.led(M, $0.a, $0.b) == 1 })
    }

    @Test func holdStoresWhatTheStripsShow() {
        let h = harness([])
        var stored: Profile?
        h.bridge.onProfileChange = { stored = $0 }
        h.bridge.fromConsole(.switch(unit: M, a: 0x10, b: 0x36, pressed: true))
        h.clock.advance(holdS + 0.01)
        h.bridge.fromConsole(.switch(unit: M, a: 0x10, b: 0x36, pressed: false))
        #expect(stored?.layouts.count == 2 && stored?.layouts[1].tracks.prefix(3) == ["T1", "T2", "T3"])
    }

    @Test func storingAPageKeepsTheOtherPages() {
        let h = harness(["T5"] + Array(repeating: nil, count: 23) + ["T29"])
        h.bridge.profile.main[Address(0x10, 0x36)] = SwitchBinding([.press: .layout(1), .hold: .layoutStore(1)])
        var stored: Profile?
        h.bridge.onProfileChange = { stored = $0 }
        h.press(M, 0x10, 0x36)
        h.clock.advance(1)
        h.press(M, bankRight.a, bankRight.b)                               // page 2: T29 first
        h.bridge.fromConsole(.switch(unit: M, a: 0x10, b: 0x36, pressed: true))
        h.clock.advance(holdS + 0.01)
        h.bridge.fromConsole(.switch(unit: M, a: 0x10, b: 0x36, pressed: false))
        #expect(stored?.layouts[0].tracks.first == "T5" && stored?.layouts[0].tracks[24] == "T29")
    }
}

@Suite struct SectionSwitches {
    /// EQ/DYN switches the bridge doesn't drive (Lock, Save, Compare, Page …) take main-unit bindings; Bypass stays fixed.
    @Test func undrivenSwitchesAreProgrammable() {
        var profile = Profile()
        profile.main[Address(eqSection, 0x04)] = SwitchBinding([.press: .transport(transportPlay)])
        profile.main[Address(eqSection, sectionBypass)] = SwitchBinding([.press: .transport(transportPlay)])
        let h = Harness(profile: profile)
        h.press(M, eqSection, 0x04)
        #expect(h.sent.filter { $0.first == transportLead }.count == 1)
        h.sent.removeAll()
        h.press(M, eqSection, sectionBypass)
        #expect(h.sent.allSatisfy { $0.first != transportLead })
    }
}

@Suite struct SoftkeyDisplays {
    /// EuControl labels its 12-key set (bank 03); the Func soft keys bound to them show the labels below the front app.
    @Test func funcKeysShowTheirEuControlLabels() {
        let h = Harness()
        var msg: Bytes = [counterLead, softkeyBankMemLoc, 0x01, softkeyLabelField]
        msg.append(u32: 19)
        msg.append(u32: 7)
        h.surface.feed(msg + Array("Verse 2".utf8))
        #expect(h.units[M]!.texts[softkeyDisplayBottom[1]] == abbreviate("Verse 2"))
        #expect(h.units[M]!.texts[softkeyDisplayBottom[0]] == "")
    }
}

@Suite struct SelectionAndFocus {
    @Test func shiftAndCmdSelect() {
        var profile = Profile()
        profile.main[Address(0x21, 0x00)] = SwitchBinding([.press: .held("modifier.shift")])
        profile.main[Address(0x21, 0x03)] = SwitchBinding([.press: .held("modifier.cmd")])
        let h = Harness(profile: profile)
        h.press(F, 2, switchSelect)
        h.bridge.fromConsole(.switch(unit: M, a: 0x21, b: 0x00, pressed: true))
        h.press(F, 4, switchSelect)
        h.bridge.fromConsole(.switch(unit: M, a: 0x21, b: 0x00, pressed: false))
        h.bridge.fromConsole(.switch(unit: M, a: 0x21, b: 0x03, pressed: true))
        h.press(F, 6, switchSelect)
        h.bridge.fromConsole(.switch(unit: M, a: 0x21, b: 0x03, pressed: false))
        #expect(h.controls(paramSelect) == [[obj(3), 0], [obj(5), 2], [obj(7), 1]])
    }

    @Test func followFocusBanksOnlyWhenOffSurface() {
        var profile = Profile()
        profile.prefs.followFocus = "on"
        let h = Harness(profile: profile)
        h.eucon(obj(5), paramFocusTrack, 1)                               // on the surface: stay
        #expect(h.bridge.objectFor(Strip(F, 0)) == obj(1))
        h.eucon(obj(28), paramFocusTrack, 1)                              // off it: bank (clamped to the last bank)
        #expect(!h.bridge.stripsFor(obj(28)).isEmpty)
    }
}

@Suite struct FocusStrip {
    @Test func lastStripFollowsFocusAndBanksSkipIt() {
        var profile = Profile()
        profile.prefs.focusStrip = "on"
        let h = Harness(profile: profile)
        let last = Strip(M, 7)
        h.eucon(obj(20), paramFocusTrack, 1)
        #expect(h.bridge.objectFor(last) == obj(20) && h.bridge.stripsFor(obj(20)) == [Strip(M, 3), last])
        h.eucon(obj(20), paramFader, 750)
        #expect(h.units[M]!.faders[7] == 772 && h.units[M]!.faders[3] == 772)   // both strips follow
        h.press(M, bankRight.a, bankRight.b)                                     // bank by the 23 banked strips
        #expect(h.bridge.objectFor(Strip(F, 0)) == obj(7) && h.bridge.objectFor(Strip(M, 6)) == obj(29))   // 29 − 23 = 6
        #expect(h.bridge.objectFor(last) == obj(20))
    }
}

@Suite struct MatchedLayouts {
    @Test func colourAndTypeLayoutsFollowTheSession() {
        var profile = Profile()
        profile.layouts = [FaderLayout(name: "Blue", tracks: [], match: "color:-15518369"), FaderLayout(name: "VCAs", tracks: [], match: "type:vca")]
        profile.main[Address(0x10, 0x36)] = SwitchBinding([.press: .layout(1)])
        profile.main[Address(0x10, 0x37)] = SwitchBinding([.press: .layout(2)])
        let h = Harness(profile: profile)
        for t in [3, 9] { h.eucon(obj(t), paramTrackColor, -15518369) }
        h.eucon(obj(20), paramTrackType, Int32(trackTypes["vca"]!))
        h.press(M, 0x10, 0x36)
        #expect([0, 1, 2].map { h.bridge.objectFor(Strip(F, $0)) } == [obj(3), obj(9), nil])
        h.eucon(obj(5), paramTrackColor, -15518369)                        // recoloured in Pro Tools: joins
        h.clock.advance(1)
        #expect([0, 1, 2].map { h.bridge.objectFor(Strip(F, $0)) } == [obj(3), obj(5), obj(9)])
        h.press(M, 0x10, 0x37)
        #expect(h.bridge.objectFor(Strip(F, 0)) == obj(20))
    }

    @Test func matchRoundTrips() throws {
        var profile = Profile()
        profile.layouts = [FaderLayout(name: "Auxes", tracks: [], match: "type:aux")]
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("match-\(UUID()).json").path
        try profile.save(to: path)
        #expect(try Profile.load(path).layouts == profile.layouts)
    }
}

@Suite struct LayoutMenu {
    @Test func funcKeysRecallLayoutsWhileTheMenuIsOn() {
        var profile = Profile()
        profile.layouts = (1...8).map { FaderLayout(name: "Lay \($0)", tracks: ["T\($0)"]) }
        let menu = Address(softkeyPanel, 0x00)
        profile.main[menu] = SwitchBinding([.press: .layoutMenu])
        let h = Harness(profile: profile)
        for t in 1...tracks { h.name(obj(t), "T\(t)") }
        let func2 = Address(softkeyPanel, consoleFuncKeys[1])
        h.press(M, menu.a, menu.b)
        #expect(h.units[M]!.texts[softkeyDisplayBottom[1]] == "Lay 2" && h.led(M, menu.a, menu.b) == 1)
        h.press(M, func2.a, func2.b)
        #expect(h.bridge.objectFor(Strip(F, 0)) == obj(2) && h.led(M, func2.a, func2.b) == 1)
        h.press(M, menu.a, menu.b)                                          // page 2: layouts 7–8
        #expect(h.units[M]!.texts[softkeyDisplayBottom[0]] == "Lay 7" && h.units[M]!.texts[softkeyDisplayBottom[2]] == "")
        h.press(M, menu.a, menu.b)                                          // off: Func keys are soft keys again
        #expect(h.led(M, menu.a, menu.b) == 0 && h.led(M, func2.a, func2.b) == 0 && h.bridge.layoutMenuPage == nil)
    }
}

@Suite struct ChannelMode {
    private func label(_ idx: UInt8, _ text: String) -> Bytes {
        var msg: Bytes = [labelLead, labelSubName, knobGroup, idx] + Bytes(repeating: 0, count: 12)
        msg.append(u32: UInt32(24 + text.utf8.count))
        msg.append(u32: UInt32(text.utf8.count))
        return msg + Array(text.utf8)
    }

    @Test func sendsPageOnTheMainUnitEncoders() {
        var profile = Profile()
        let sw = Address(softkeyPanel, 0x00)
        profile.main[sw] = SwitchBinding([.press: .channel(pageSends)])
        let h = Harness(profile: profile)
        h.press(M, sw.a, sw.b)
        h.surface.feed(label(0, "a PRINT"))
        h.surface.feed(label(1, "b BAND"))
        h.clock.advance(1)
        #expect(h.units[M]!.texts[Address(0, stripKnobCell[stripKnobUpper]!)] == abbreviate("a PRINT"))
        #expect(h.led(M, sw.a, sw.b) == 1)
        h.sent.removeAll()
        h.bridge.fromConsole(.encoder(unit: M, a: 1, b: stripKnobUpper, delta: 1))
        #expect(h.sent.contains { $0.first == knobLead && $0[1] == knobKindValue && $0[3] == 1 })
        h.press(M, sw.a, sw.b)                                             // again: pan back on the encoders
        #expect(h.bridge.channelPage == nil && h.led(M, sw.a, sw.b) == 0)
    }
}

@Suite struct PeakHold {
    @Test func peakDotHoldsThenFalls() {
        let h = Harness()
        nonisolated(unsafe) var t = 0.0
        h.bridge.now = { t }
        h.bridge.meterInputs[obj(1)] = [.left: 0x7f]
        h.bridge.paint(Strip(F, 0))
        let peak = h.units[F]!.meters[0]!.1
        #expect(peak != 0 && peak.nonzeroBitCount == 1)
        h.bridge.meterInputs[obj(1)] = [.left: 0x20]                    // quieter: the dot stays
        t = 2; h.bridge.paint(Strip(F, 0))
        #expect(h.units[F]!.meters[0]!.1 == peak)
        t = 2 + peakHoldS + 0.1; h.bridge.paint(Strip(F, 0))             // held long enough: follows the level
        #expect(h.units[F]!.meters[0]!.1 < peak)
    }
}

@Suite struct GroupSpill {
    @Test func spillsTheTracksSharingTheGroupColour() {
        var profile = Profile()
        profile.strip[switchSolo] = SwitchBinding([.press: .track(.groupSpill)])
        let h = Harness(profile: profile)
        for t in 1...tracks { h.eucon(obj(t), paramGroupColor, Int32(noGroupColor)) }
        for t in [17, 18, 19, 20] { h.eucon(obj(t), paramGroupColor, -15448225) }
        h.press(F, 1, switchSolo)                                          // track 2: in no group, nothing happens
        #expect(h.bridge.layout == nil)
        h.press(M, 2, switchSolo)                                          // strip 19 = track 19
        let shown = h.bridge.bankStrips.compactMap { h.bridge.objectFor($0) }
        #expect(shown == [obj(19), obj(17), obj(18), obj(20)])
        h.press(M, 2, switchSolo)                                          // again: back
        #expect(h.bridge.layout == nil)
    }
}

/// D-Command Guide p.46: a single press applies to the next operation, held to every one while held, a double press
/// latches (flashing) until pressed again.
@Suite struct DoToAll {
    private func muteCount(_ h: Harness) -> Int {
        h.sent.removeAll()
        h.press(F, 0, switchMute)
        return h.controls(paramMute).count
    }
    private func hold(_ h: Harness, _ pressed: Bool) {
        h.bridge.fromConsole(.switch(unit: M, a: doToAll.a, b: doToAll.b, pressed: pressed))
    }

    @Test func singlePressAppliesToTheNextOperationOnly() {
        let h = Harness()
        h.press(M, doToAll.a, doToAll.b)
        #expect(h.led(M, doToAll.a, doToAll.b) == 1)
        #expect(muteCount(h) == tracks)
        #expect(h.led(M, doToAll.a, doToAll.b) == 0)
        #expect(muteCount(h) == 1)
    }

    @Test func heldAppliesWhileHeldAndNothingAfter() {
        let h = Harness()
        hold(h, true)
        #expect(muteCount(h) == tracks && muteCount(h) == tracks)
        hold(h, false)
        #expect(muteCount(h) == 1)
    }

    @Test func doublePressLatchesAndFlashesUntilPressedAgain() {
        let h = Harness()
        nonisolated(unsafe) var t = 0.0
        h.bridge.now = { t }
        h.press(M, doToAll.a, doToAll.b)
        t = doublePressS / 2
        h.press(M, doToAll.a, doToAll.b)
        #expect(muteCount(h) == tracks && muteCount(h) == tracks)
        let lit = [h.led(M, doToAll.a, doToAll.b)]
        h.bridge.tick()
        #expect(lit + [h.led(M, doToAll.a, doToAll.b)] == [1, 0] || lit + [h.led(M, doToAll.a, doToAll.b)] == [0, 1])
        t = 5
        h.press(M, doToAll.a, doToAll.b)
        #expect(muteCount(h) == 1 && h.led(M, doToAll.a, doToAll.b) == 0)
    }

    @Test func aSlowSecondPressCancelsTheSinglePress() {
        let h = Harness()
        nonisolated(unsafe) var t = 0.0
        h.bridge.now = { t }
        h.press(M, doToAll.a, doToAll.b)
        t = doublePressS * 2
        h.press(M, doToAll.a, doToAll.b)
        #expect(muteCount(h) == 1)
    }
}

@Suite struct OptionTouch {
    @Test func optionHeldThenTouchResetsTheFader() {       // D-Command Guide p.47: Option + touch = 0 dB
        let h = Harness()
        h.bridge.fromConsole(.switch(unit: M, a: modOption.a, b: modOption.b, pressed: true))
        h.bridge.fromConsole(.switch(unit: F, a: 0, b: faderTouchB, pressed: true))
        #expect(h.controls(paramReset) == [[obj(1), 0]])
    }

    @Test func theHeldFaderDoesNotUndoTheResetAndDrivesToItOnRelease() {
        let h = Harness()
        h.eucon(obj(1), paramFader, 401)
        h.bridge.fromConsole(.switch(unit: M, a: modOption.a, b: modOption.b, pressed: true))
        h.bridge.fromConsole(.switch(unit: F, a: 0, b: faderTouchB, pressed: true))
        h.eucon(obj(1), paramFader, 750)                                   // EuControl applies the reset
        h.bridge.fromConsole(.fader(unit: F, strip: 0, position: euconToDcmd(401)))   // the hand still holds it at 401
        #expect(h.controls(paramFader).isEmpty)
        h.bridge.fromConsole(.switch(unit: F, a: 0, b: faderTouchB, pressed: false))
        #expect(h.units[F]!.faders[0] == euconToDcmd(750))
    }
}

@Suite struct TransportRecord {
    @Test func recordSendsButtonZeroAndItsLEDFollowsEuControlsFlash() {   // iPad capture 2026-12-01 12:50:05
        let h = Harness()
        let record = Address(transportPanel, 0x07)
        h.press(M, record.a, record.b)
        #expect(h.sent.contains([transportLead, transportKind, transportRecord, transportCommand, 0, 0, 0, 1]))
        for (value, lit) in [(1, 1), (0, 0)] {                             // EuControl flashes it while armed
            h.surface.feed([transportLead, transportKind, transportRecord, transportState, 0, 0, 0, UInt8(value)])
            #expect(h.led(M, record.a, record.b) == lit)
        }
    }

    @Test func rtzSendsGoToStart() {                                       // iPad 12:50:21, "go to start"
        let h = Harness()
        h.press(M, transportPanel, 0x0E)
        #expect(h.sent.contains([transportLead, transportKind, transportGoToStart, transportCommand, 0, 0, 0, 1]))
    }
}

/// D-Command Guide p.47: Set to Default + a channel's Select resets its volume to 0 dB; tap / hold / latch as Do To All.
@Suite struct SetToDefault {
    @Test func tapThenSelectResetsThatFaderOnceAndDoesNotSelect() {
        let h = Harness()
        h.press(M, setToDefault.a, setToDefault.b)
        #expect(h.led(M, setToDefault.a, setToDefault.b) == 1)
        h.press(F, 0, switchSelect)
        #expect(h.controls(paramReset) == [[obj(1), 0]] && h.controls(paramSelect).isEmpty)
        #expect(h.controls(paramFaderTouch) == [[obj(1), 1], [obj(1), 0]])   // reset applies to the touched control
        h.clock.advance(1)
        h.sent.removeAll()
        h.press(F, 0, switchSelect)                                        // spent: a plain select again
        #expect(h.controls(paramReset).isEmpty && h.controls(paramSelect).count == 1)
    }

    @Test func withDoToAllEveryTrackResets() {
        let h = Harness()
        h.press(M, setToDefault.a, setToDefault.b)
        h.press(M, doToAll.a, doToAll.b)
        h.press(F, 0, switchSelect)
        #expect(h.controls(paramReset).count == tracks)
    }
}

/// EuControl sends no 9a 01 meter records for the Master track (dump80), only the 0x95 level stream.
@Suite struct MasterMeters {
    private func stream(_ o: UInt32, _ byte: UInt8) -> Bytes { Bytes(hex: "95000000 00000010 00000001") + [byte, UInt8(o), 0, 0] }

    @Test func aTrackWithoutMeterRecordsMetersFromTheLevelStream() {
        let h = Harness()
        h.surface.feed(stream(obj(1), 0x55))                               // -20 dB
        let words = h.units[F]!.meters[0]!
        #expect(words.0 == levelBits(0xAA) && words.2 == levelBits(0xAA))  // both columns: one value for a stereo bus
    }

    @Test func meterRecordsWinOverTheStream() {
        let h = Harness()
        h.bridge.meterFromEucon(MeterSample(kind: .left, object: obj(1), value: 0xFF))
        h.surface.feed(stream(obj(1), 0x55))
        #expect(h.units[F]!.meters[0]!.0 == levelBits(0xFF))
    }
}
