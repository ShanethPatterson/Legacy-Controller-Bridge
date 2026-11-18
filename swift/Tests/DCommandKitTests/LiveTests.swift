// Live test without the console (Swift port of tools/live_test.py): the real EUCON server and Bridge against the
// running EuControl + Pro Tools, console input simulated, console state held in memory. Each scenario puts back what
// it changes. Use a throwaway session; EuControl must have "Avid Control-4401" as its surface; stop the real bridge.
//   DCOMMAND_LIVE=1 swift test --filter Live
import Foundation
import Testing
@testable import DCommandKit

private let F = "D-CMD-F", M = "D-CMD-M"
private let trackDataTimeoutS = 30.0, echoTimeoutS = 3.0
private let faderTestValue: Int32 = 400                  // EUCON units, well below unity

final class LiveRig: @unchecked Sendable {
    let queue = DispatchQueue(label: "live")
    let surface = EuconSurface()
    let server: EuconServer
    let units = [F: UnitState(), M: UnitState()]
    var bridge: Bridge!

    init() throws {
        server = EuconServer(surface: surface, queue: queue)
        let (queue, units) = (queue, units)
        bridge = Bridge(surface: surface, hardware: try Hardware(units: defaultUnits),
                        schedule: { delay, work in
                            let item = DispatchWorkItem(block: work)
                            queue.asyncAfter(deadline: .now() + delay, execute: item)
                            return { item.cancel() }
                        },
                        worker: { unit, fn in fn(units[unit]!) })
        try queue.sync { try server.start() }
        timer.schedule(deadline: .now(), repeating: blinkHalfPeriodS)
        timer.setEventHandler { [bridge] in bridge!.refreshStatus(); bridge!.tick() }
        timer.resume()
    }

    private lazy var timer = DispatchSource.makeTimerSource(queue: queue)

    deinit { timer.cancel(); queue.sync { server.stop() } }

    func on<T>(_ work: (Bridge) -> T) -> T { queue.sync { work(bridge) } }

    func until(_ timeout: Double = echoTimeoutS, _ predicate: (Bridge) -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if on(predicate) { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return on(predicate)
    }

    func press(_ unit: String, _ a: UInt8, _ b: UInt8) {
        on { $0.fromConsole(.switch(unit: unit, a: a, b: b, pressed: true)); $0.fromConsole(.switch(unit: unit, a: a, b: b, pressed: false)) }
    }

    func hold(_ unit: String, _ address: Address, _ pressed: Bool) {
        on { $0.fromConsole(.switch(unit: unit, a: address.a, b: address.b, pressed: pressed)) }
    }

    func state(_ strip: Int, _ param: UInt32) -> Int? { on { stripState($0, strip, param) } }
}

/// For `until` predicates, which already run on the rig's queue.
private func stripState(_ b: Bridge, _ strip: Int, _ param: UInt32) -> Int? {
    b.objectFor(Strip(F, strip)).flatMap { b.controls[$0]?[param] }
}

@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["DCOMMAND_LIVE"] != nil))
struct Live {
    static let rig: LiveRig = {
        let rig = try! LiveRig()
        precondition(rig.until(trackDataTimeoutS) { $0.status == nil && !$0.names.isEmpty },
                     "no track data from EuControl: is its surface set to Avid Control-4401?")
        Thread.sleep(forTimeInterval: 1)                      // let the initial state burst settle
        return rig
    }()
    var rig: LiveRig { Self.rig }

    @Test func mute() {
        let before = rig.state(0, paramMute) ?? 0
        rig.press(F, 0, switchMute)
        #expect(rig.until { stripState($0, 0, paramMute) != before })
        rig.press(F, 0, switchMute)
        #expect(rig.until { stripState($0, 0, paramMute) == before })
    }

    @Test func soloAndSoloClear() {
        rig.press(F, 1, switchSolo)
        #expect(rig.until { !$0.mutes.soloed.isEmpty })
        #expect(rig.until { _ in rig.units[M]!.leds[soloClear] == 1 })
        rig.press(M, soloClear.a, soloClear.b)
        #expect(rig.until { $0.mutes.soloed.isEmpty })
        #expect(rig.until { _ in rig.units[M]!.leds[soloClear] == 0 })
    }

    @Test func faderMoveEchoes() {
        guard let before = rig.state(0, paramFader), let obj = rig.on({ $0.objectFor(Strip(F, 0)) }) else {
            Issue.record("strip 1 has no fader value"); return
        }
        rig.on { $0.fromConsole(.switch(unit: F, a: 0, b: faderTouchB, pressed: true)) }
        rig.on { $0.fromConsole(.fader(unit: F, strip: 0, position: euconToDcmd(Int(faderTestValue)))) }
        rig.on { $0.fromConsole(.switch(unit: F, a: 0, b: faderTouchB, pressed: false)) }
        Thread.sleep(forTimeInterval: 0.5)
        let echoed = rig.on { $0.surface.value(obj, paramFader) }
        #expect(echoed.map { abs(Int($0) - Int(faderTestValue)) <= 2 } == true, "EuControl echo \(String(describing: echoed))")
        restoreFader(obj, Int32(before))
        #expect(rig.until { $0.surface.value(obj, paramFader) == Int32(before) })
    }

    @Test func doToAllMute() {
        let tracks = rig.on { Array($0.surface.trackObjects.values) }
        let before = rig.on { b in Dictionary(uniqueKeysWithValues: tracks.map { ($0, (b.controls[$0]?[paramMute] ?? 0) != 0) }) }
        let target = !(before[rig.on { $0.objectFor(Strip(F, 0)) }!] ?? false)
        rig.hold(M, doToAll, true)
        rig.press(F, 0, switchMute)
        rig.hold(M, doToAll, false)
        let followed = rig.until { b in tracks.allSatisfy { ((b.controls[$0]?[paramMute] ?? 0) != 0) == target || b.names[$0]?.hasPrefix("Master") == true } }
        #expect(followed)
        rig.on { b in
            for o in tracks where ((b.controls[o]?[paramMute] ?? 0) != 0) != before[o] {
                b.surface.sendControl(o, paramMute, 1, flags: controlFlagsTap[paramMute]!)
            }
        }
        #expect(rig.until { b in tracks.allSatisfy { ((b.controls[$0]?[paramMute] ?? 0) != 0) == before[$0] } })
    }

    @Test func stripAutomationCycles() {
        let before = rig.state(0, paramAutomation) ?? autoOff
        rig.press(F, 0, switchAutoMode)
        #expect(rig.until { stripState($0, 0, paramAutomation) == Bridge.nextAuto(before) })
        rig.on { b in b.surface.sendControl(b.objectFor(Strip(F, 0))!, paramAutomation, Int32(before), flags: controlFlagsAutomation) }
        #expect(rig.until { stripState($0, 0, paramAutomation) == before })
    }

    /// New in the Swift port, never run live: strip 1's sends on the faders, then back.
    @Test func sendsOnFaders() {
        rig.on { $0.stripAction(.track(.sendsOnFaders), Strip(F, 0)) }
        #expect(rig.until { $0.sendsObj != nil })
        Thread.sleep(forTimeInterval: 1)
        let cells = rig.on { b in b.sendsStrips().map { rig.units[$0.unit]!.texts[Address(UInt8($0.index), nameCell)] ?? "" } }
        let leds = customFaderLEDs.map { rig.units[M]!.leds[$0] ?? 0 }
        Log.write(.info, "live", "sends on faders: name cells \(cells), Custom Fader LEDs \(leds)")
        #expect(leds.allSatisfy { $0 == 1 })
        #expect(cells.count == knobSlots && cells.contains { !$0.isEmpty })
        rig.on { $0.stripAction(.track(.sendsOnFaders), Strip(F, 0)) }
        #expect(rig.until { $0.sendsObj == nil })
    }

    /// The EQ / DYN Page switch steps the focused plug-in's parameter pages and shows "Pg n/m" (needs multi-page
    /// plug-ins on the focused track, e.g. EQuilibrium and Compassion on the TEST session's Audio 16).
    @Test(arguments: [eqSection, dynSection]) func pageSwitch(_ section: UInt8) {
        Thread.sleep(forTimeInterval: 1)                              // a previous test's prime() settles
        var shown: [String] = []
        for i in 0..<4 {
            rig.press(M, section, sectionPageSwitch[section]!)
            if i == 0 { _ = rig.until(3) { _ in rig.units[M]!.texts[Address(section, 0x00)]?.hasPrefix("Pg ") == true } }
            else { Thread.sleep(forTimeInterval: 0.4) }                // inside readoutHoldS
            let display = rig.units[M]!.texts[Address(section, 0x00)] ?? ""
            shown.append("\(display) [\(rig.on { $0.sections.names[0] ?? "-" })]")
        }
        Log.write(.info, "live", "Page presses (section \(section)): \(shown)")
        #expect(shown.allSatisfy { $0.hasPrefix("Pg ") })
        while rig.on({ $0.sections.paramPage }) != 0 { rig.press(M, section, sectionPageSwitch[section]!); Thread.sleep(forTimeInterval: 0.45) }
        rig.on { $0.sections.page = nil; $0.sections.prime() }
    }

    /// Read-only: every insert's parameter names on the focused track, and what autoMap makes of them.
    @Test func readInsertParameters() {
        rig.on { $0.sections.page = nil; $0.sections.show(pageInserts) {} }
        Thread.sleep(forTimeInterval: 0.6)
        let slots = rig.on { b in (0..<knobSlots).map { b.sections.names[$0] ?? "" } }
        for (slot, label) in slots.enumerated() where label.count > 2 {
            nonisolated(unsafe) var result: [String]?
            rig.on { $0.sections.readParameters(slot: slot) { pages in result = pages.flatMap { p in p.keys.sorted().map { p[$0]! } }.filter { !$0.isEmpty } } }
            #expect(rig.until(10) { _ in result != nil })
            let params = result ?? []
            Log.write(.info, "live", "\(label): \(params.count) parameters \(params)")
            Log.write(.info, "live", "  eq \(autoMap(params, section: .eq).map { "\($0.key.band ?? "")\($0.key.role)=\($0.value)" }.sorted())")
            Log.write(.info, "live", "  dyn \(autoMap(params, section: .dynamics).map { "\($0.key.role)=\($0.value)" }.sorted())")
            #expect(!params.isEmpty)
        }
        rig.on { $0.sections.page = nil; $0.sections.prime() }
    }

    /// A knob whose parameter sits on another of EuControl's parameter pages goes there first (EQuilibrium: Lo Gain is
    /// on page 1, the Page switch has moved to page 2). Touch only: nothing changes in the session.
    @Test func touchFindsParameterOnAnotherPage() {
        Thread.sleep(forTimeInterval: 1)
        let lfGain = Address(eqSection, eqKnobs["LF"]![2])
        rig.press(M, eqSection, sectionPageSwitch[eqSection]!)
        _ = rig.until(3) { _ in rig.units[M]!.texts[Address(eqSection, 0x00)]?.hasPrefix("Pg ") == true }
        Thread.sleep(forTimeInterval: 0.2)
        rig.hold(M, lfGain, true)
        let found = rig.until(3) { b in b.sections.touched[lfGain].map { b.sections.names[$0] } == "Lo Gain" }
        Log.write(.info, "live", "touch on page 2 -> param page \(rig.on { $0.sections.paramPage }), slot \(String(describing: rig.on { $0.sections.touched[lfGain] }))")
        rig.hold(M, lfGain, false)
        #expect(found && rig.on { $0.sections.paramPage } == 0)
        rig.on { $0.sections.page = nil; $0.sections.prime() }
    }

    /// LF Q on a plug-in whose Lo slot shows Freq (EQuilibrium): the knob's Select flips it to Lo Q. Touch only.
    @Test func lfQFlipsSharedSlot() {
        Thread.sleep(forTimeInterval: 1)
        let lfQ = Address(eqSection, eqKnobs["LF"]![0])
        rig.hold(M, lfQ, true)
        let found = rig.until(3) { b in b.sections.touched[lfQ].map { b.sections.names[$0] } == "Lo Q" }
        rig.hold(M, lfQ, false)
        #expect(found)
        rig.on { $0.sections.page = nil; $0.sections.prime() }         // the slot shows Lo Q until EuControl's next page
    }

    /// The plug-in map driver on its own: LF Q through the Inserts page -> IVORY5 "Lo_Q" (autoMap), touch only.
    @Test func reachMappedOpensInsert() {
        Thread.sleep(forTimeInterval: 1)
        nonisolated(unsafe) var knob: Int?? = nil
        rig.on { $0.sections.reachMapped(eqSection, eqKnobs["LF"]![0]) { knob = $0 } }
        #expect(rig.until(30) { _ in knob != nil })
        let name = rig.on { b in (knob ?? nil).flatMap { b.sections.names[$0] } }
        Log.write(.info, "live", "reachMapped LF Q -> knob \(String(describing: knob)) \(name ?? "-")")
        #expect(name == "Lo_Q")
        rig.on { $0.sections.page = nil; $0.sections.prime() }
    }

    /// Cycle steps the EQ section to a mapped insert (Audio 16: AIR Enhancer, IVORY5) and its knobs follow; touch only.
    @Test func cycleToMappedInsert() {
        focus("Audio 16")
        var seen: [String] = []
        let lfGain = Address(eqSection, eqKnobs["LF"]![2])
        for _ in 0..<4 {
            rig.press(M, eqSection, sectionCycleSwitch)
            Thread.sleep(forTimeInterval: 1)
            _ = rig.until(15) { $0.sections.page != pageInserts }        // inserts read, EuControl's pages back
            let plugin = rig.on { $0.sections.cycled[eqSection] }
            rig.hold(M, lfGain, true)
            _ = rig.until(8) { $0.sections.touched[lfGain] != nil }
            let knob = rig.on { b in b.sections.touched[lfGain].flatMap { b.sections.names[$0] } }
            rig.hold(M, lfGain, false)
            seen.append("\(plugin ?? "EuControl"): \(knob ?? "-")")
            Thread.sleep(forTimeInterval: 0.6)
        }
        Log.write(.info, "live", "cycle: \(seen)")
        #expect(seen.contains { $0.hasPrefix("IVORY5: Lo_gain") })
        rig.on { $0.sections.cycled.removeAll(); $0.sections.page = nil; $0.sections.prime() }
    }

    /// Protocol probe (read-only): does pressing the EQ / Dynamics page button again cycle to the next plug-in?
    @Test func cycleProbe() {
        focus("Audio 16")
        for page in [pageEQ, pageDynamics] {
            rig.on { $0.sections.page = nil; $0.sections.show(page) {} }
            Thread.sleep(forTimeInterval: 0.6)
            var titles = [rig.on { $0.sections.pluginNames[pageSection(page)] ?? "-" }]
            for _ in 0..<3 {
                rig.on { $0.sections.tap(knobKindPush, pageGroup, page) }
                Thread.sleep(forTimeInterval: 0.6)
                titles.append(rig.on { b in "\(b.sections.pluginNames[pageSection(page)] ?? "-") [\(b.sections.names[0] ?? "-")]" })
            }
            Log.write(.info, "live", "page \(page) re-press: \(titles)")
        }
        rig.on { $0.sections.page = nil; $0.sections.prime() }
    }

    /// Protocol probe: which per-track params EuControl reports, and how select values 0–3 act (restores selection).
    @Test func selectAndParamsProbe() {
        let objs = rig.on { b in b.surface.trackObjects.sorted { $0.key < $1.key }.map(\.value) }
        let params = rig.on { b in Set(objs.flatMap { (b.controls[$0] ?? [:]).keys }).sorted() }
        Log.write(.info, "live", "tracks \(rig.on { b in objs.map { b.names[$0] ?? "?" } })")
        Log.write(.info, "live", "params seen: \(params)")
        for p in params {
            let values = rig.on { b in objs.map { b.controls[$0]?[p] ?? -1 } }
            if Set(values).count > 1 { Log.write(.info, "live", "  p\(p) varies: \(values)") }
        }
        let before = rig.on { b in objs.filter { (b.controls[$0]?[paramSelect] ?? 0) != 0 } }
        func selected() -> [String] { rig.on { b in objs.filter { (b.controls[$0]?[paramSelect] ?? 0) != 0 }.map { b.names[$0] ?? "?" } } }
        rig.on { $0.surface.sendControl(objs[0], paramSelect, 0, flags: controlFlagsTap[paramSelect]!) }
        Thread.sleep(forTimeInterval: 0.5)
        Log.write(.info, "live", "select T1 (0): \(selected())")
        for value: Int32 in [0, 1, 2, 3] {
            rig.on { $0.surface.sendControl(objs[2], paramSelect, value, flags: controlFlagsTap[paramSelect]!) }
            Thread.sleep(forTimeInterval: 0.5)
            Log.write(.info, "live", "then T3 value \(value): \(selected())")
            rig.on { $0.surface.sendControl(objs[0], paramSelect, 0, flags: controlFlagsTap[paramSelect]!) }
            Thread.sleep(forTimeInterval: 0.5)
        }
        for o in before.prefix(1) { rig.on { $0.surface.sendControl(o, paramSelect, 0, flags: controlFlagsTap[paramSelect]!) } }
    }

    /// Protocol probe: toggle candidate params on Audio 1 and watch the echo (each restored).
    @Test func safeParamsProbe() {
        let obj = rig.on { b in b.surface.trackObjects.sorted { $0.key < $1.key }.first!.value }
        let watch: [UInt32] = [13, 14, 15, 16, 19, 23]
        func state() -> String { rig.on { b in watch.map { "p\($0)=\(b.surface.value(obj, $0).map(String.init) ?? "-")" }.joined(separator: " ") } }
        Log.write(.info, "live", "start: \(state())")
        for param in [paramSolo] {                                   // never rec: PT raises a modal dialog
            for value: Int32 in [2, 3, 1] {
                rig.on { $0.surface.sendControl(obj, param, value, flags: controlFlagsTap[param]!) }
                Thread.sleep(forTimeInterval: 0.6)
                Log.write(.info, "live", "p\(param) value \(value): \(state())")
                rig.on { $0.surface.sendControl(obj, param, value, flags: controlFlagsTap[param]!) }   // same again = undo
                Thread.sleep(forTimeInterval: 0.6)
                Log.write(.info, "live", "  again: \(state())")
            }
        }
    }

    /// Plays 3 s (the session needs audio) and checks levels and GR reach the strip and section meters; stops.
    @Test func metersDuringPlayback() {
        focus("Audio 16")
        rig.press(M, 0x18, 0x06)                                          // Play
        var peak: [String: String] = [:], section: [UInt8: String] = [:]
        let end = Date().addingTimeInterval(3)
        while Date() < end {
            Thread.sleep(forTimeInterval: 0.1)
            for unit in [F, M] {
                for (strip, m) in rig.on({ _ in rig.units[unit]!.meters }) where m.0 != 0 || m.2 != 0 {
                    peak["\(unit == F ? "F" : "M")\(strip + 1)"] = String(format: "%08x/%08x", m.0, m.2)
                }
            }
            for (kind, v) in rig.on({ _ in rig.units[M]!.sectionMeters }) where v != 0 { section[kind] = String(format: "%08x", v) }
        }
        rig.press(M, 0x18, 0x05)                                          // Stop
        let names = rig.on { b in Dictionary(uniqueKeysWithValues: b.hw.strips.map { s in
            ("\(s.unit == F ? "F" : "M")\(s.index + 1)", b.objectFor(s).flatMap { b.names[$0] } ?? "-") }) }
        Log.write(.info, "live", "meters: \(peak.sorted { $0.key < $1.key }.map { "\($0.key) \(names[$0.key] ?? "") \($0.value)" })")
        Log.write(.info, "live", "section meters: \(section)")
        #expect(!peak.isEmpty)
    }

    /// Read-only: every per-track param that differs between tracks (look for VCA membership, colours, types).
    @Test func paramsProbe() {
        let objs = rig.on { b in b.surface.trackObjects.sorted { $0.key < $1.key }.map(\.value) }
        Log.write(.info, "live", "tracks \(rig.on { b in objs.map { b.names[$0] ?? "?" } })")
        for p in rig.on({ b in Set(objs.flatMap { (b.controls[$0] ?? [:]).keys }).sorted() }) {
            let values = rig.on { b in objs.map { b.controls[$0]?[p] ?? -1 } }
            if Set(values).count > 1 { Log.write(.info, "live", "  p\(p): \(values)") }
        }
        let texts = rig.on { b in objs.map { b.faderTexts[$0] ?? "" } }
        Log.write(.info, "live", "fader texts: \(texts)")
    }

    /// Channel mode, Inserts page: the main unit's upper displays name Audio 16's inserts. Read-only.
    @Test func channelModeInserts() {
        focus("Audio 16")
        rig.on { $0.toggleChannel(pageInserts) }
        Thread.sleep(forTimeInterval: 1)
        let cells = rig.on { b in b.channelStrips().map { rig.units[$0.unit]!.texts[Address(UInt8($0.index), stripKnobCell[stripKnobUpper]!)] ?? "" } }
        Log.write(.info, "live", "channel inserts: \(cells)")
        #expect(cells.filter { !$0.isEmpty }.count >= 4)
        rig.on { $0.toggleChannel(pageInserts) }
    }

    /// Protocol probe: which transport buttons 0 and 5 are (EuControl reports 0–6). Each pressed, then again to undo.
    @Test func transportButtonsProbe() {
        nonisolated(unsafe) var states: [String] = []
        rig.on { b in
            let forward = b.surface.onTransport
            b.surface.onTransport = { button, value in states.append("\(button)=\(value)"); forward(button, value) }
        }
        func counter() -> String { rig.units[M]!.counter ?? "-" }
        func forward() {
            rig.on { $0.surface.sendTransport(transportFF, value: 1) }
            Thread.sleep(forTimeInterval: 1)
            rig.on { $0.surface.sendTransport(transportFF, value: 0) }
            Thread.sleep(forTimeInterval: 0.5)
        }
        for button: UInt8 in [0, 5] {
            forward()
            let before = counter()
            rig.on { $0.surface.sendTransport(button) }
            Thread.sleep(forTimeInterval: 0.8)
            Log.write(.info, "live", "transport \(button): counter \(before) -> \(counter())")
        }
        rig.on { $0.surface.sendTransport(0) }                                  // leave it at the start
        Thread.sleep(forTimeInterval: 0.8)
        let start = counter()
        rig.on { $0.surface.sendTransport(5) }
        Thread.sleep(forTimeInterval: 0.8)
        Log.write(.info, "live", "from the start, transport 5: \(start) -> \(counter())")
        rig.on { $0.surface.sendTransport(0) }
    }

    /// Channel mode navigation: Sel on the IVORY5 strip opens it, Back returns to the slot list. Read-only.
    @Test func channelModeOpensInsert() {
        focus("Audio 16")
        rig.on { $0.toggleChannel(pageInserts) }
        Thread.sleep(forTimeInterval: 1)
        func cells() -> [String] { rig.on { b in b.channelStrips().map { rig.units[$0.unit]!.texts[Address(UInt8($0.index), stripKnobCell[stripKnobUpper]!)] ?? "" } } }
        guard let strip = rig.on({ $0.channelStrips() }).dropFirst(5).first else { Issue.record("no main unit"); return }
        rig.press(strip.unit, UInt8(strip.index), encoderSelUpper)
        Thread.sleep(forTimeInterval: 1)
        let opened = cells()
        rig.on { $0.channelBack() }
        Thread.sleep(forTimeInterval: 1)
        let back = cells()
        Log.write(.info, "live", "opened: \(opened) back: \(back)")
        #expect(opened.contains("Lo_gai") || opened.contains { $0.lowercased().contains("lo") })
        #expect(back.first?.hasPrefix("a") == true)
        rig.on { $0.toggleChannel(pageInserts) }
    }

    /// Read-only: what EuControl's Input, Group and Mix pages hold for the focused track.
    @Test func otherPagesProbe() {
        for page: UInt8 in [1, 6, 7, 8] {
            rig.on { $0.sections.page = nil; $0.sections.show(page) {} }
            Thread.sleep(forTimeInterval: 0.8)
            Log.write(.info, "live", "page \(page): \(rig.on { b in (0..<knobSlots).map { "\(b.sections.names[$0] ?? "-")=\(b.sections.values[$0] ?? "")" } })")
        }
        rig.on { $0.sections.page = nil; $0.sections.prime() }
    }

    /// Read-only probe: how a VCA names its group (Group / Mix pages and params with VCA 1 focused, then Audio 17).
    @Test func vcaProbe() {
        for name in ["VCA 1", "Audio 17"] {
            focus(name)
            let obj = rig.on { b in b.names.first { $0.value == name }!.key }
            Log.write(.info, "live", "\(name) params: \(rig.on { b in (b.controls[obj] ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" } })")
            for page: UInt8 in [6, 7] {
                rig.on { $0.sections.page = nil; $0.sections.show(page) {} }
                Thread.sleep(forTimeInterval: 0.8)
                Log.write(.info, "live", "\(name) page \(page): \(rig.on { b in (0..<knobSlots).map { "\(b.sections.names[$0] ?? "-")=\(b.sections.values[$0] ?? "")" } })")
            }
        }
        focus("Audio 16")
        rig.on { $0.sections.page = nil; $0.sections.prime() }
    }

    /// VCA spill: VCA 1 and the tracks it controls at the right end (TEST session: Audio 17–20). Focus only.
    @Test func vcaSpill() {
        let vca = rig.on { b in b.names.first { $0.value == "VCA 1" }!.key }
        rig.on { $0.folderSpill(vca) }
        _ = rig.until(5) { $0.layout != nil }
        let shown = rig.on { b in b.bankStrips.compactMap { b.objectFor($0).flatMap { b.names[$0] } } }
        Log.write(.info, "live", "VCA spill: \(shown)")
        #expect(shown == ["VCA 1", "Audio 17", "Audio 18", "Audio 19", "Audio 20"])
        rig.on { $0.setLayout(nil) }
        focus("Audio 16")
    }

    /// Puts Audio 1's fader back at unity (an earlier run's restore went without touch and did not stick).
    @Test func restoreAudio1Unity() {
        let obj = rig.on { b in b.names.first { $0.value == "Audio 1" }!.key }
        restoreFader(obj, 750)
        #expect(rig.until { $0.surface.value(obj, paramFader) == 750 })
        Log.write(.info, "live", "Audio 1 fader \(String(describing: rig.on { $0.surface.value(obj, paramFader) })) \(rig.on { $0.faderTexts[obj] ?? "" })")
    }
}

/// A fader write sticks only inside a touch, as a hand on the fader (param 12).
private func restoreFader(_ obj: UInt32, _ value: Int32) {
    Live.rig.on { b in
        b.surface.sendControl(obj, paramFaderTouch, 1)
        b.surface.sendControl(obj, paramFader, value)
    }
    Thread.sleep(forTimeInterval: 0.3)
    Live.rig.on { $0.surface.sendControl(obj, paramFaderTouch, 0) }
    Thread.sleep(forTimeInterval: 0.3)
}

/// Select (focus) the track with that name, as a click in Pro Tools would.
private func focus(_ name: String) {
    Live.rig.on { b in
        if let obj = b.names.first(where: { $0.value == name })?.key {
            b.surface.sendControl(obj, paramSelect, selectTapValue, flags: controlFlagsTap[paramSelect]!)
        }
    }
    Thread.sleep(forTimeInterval: 0.8)
}

private func pageSection(_ page: UInt8) -> UInt8 { page == pageEQ ? eqSection : dynSection }

/// The app's on-screen console: a real Engine's mirror shows the session, and simulated input works like the console.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["DCOMMAND_LIVE_ENGINE"] != nil))
struct LiveEngine {
    @Test func mirrorAndSimulate() throws {
        let engine = try Engine(profile: Profile())
        try engine.start()
        defer { engine.stop() }
        func console() -> [String: UnitSnapshot] {
            nonisolated(unsafe) var out: [String: UnitSnapshot]?
            let done = DispatchSemaphore(value: 0)
            engine.console { out = $0; done.signal() }
            while done.wait(timeout: .now() + 0.01) == .timedOut { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            return out!
        }
        let end = Date().addingTimeInterval(30)
        while Date() < end, console()[F]?.texts[Address(0, nameCell)].map({ !$0.isEmpty && $0 != "Bridge" }) != true { Thread.sleep(forTimeInterval: 0.2) }
        let names = (0..<16).map { console()[F]?.texts[Address(UInt8($0), nameCell)] ?? "" }
        Log.write(.info, "live", "mirror names: \(names)")
        #expect(names[0] == abbreviate("Audio 1"))
        for _ in 0..<2 {
            engine.simulate(.switch(unit: F, a: 0, b: switchMute, pressed: true))
            engine.simulate(.switch(unit: F, a: 0, b: switchMute, pressed: false))
            Thread.sleep(forTimeInterval: 0.8)
            Log.write(.info, "live", "mirror mute LED: \(String(describing: console()[F]?.leds[Address(0, switchMute)]))")
        }
        #expect(console()[F]?.leds[Address(0, switchMute)] == 0)
    }
}
