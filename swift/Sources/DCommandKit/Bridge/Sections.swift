/// D-Command EQ and DYN sections <-> the emulated Avid Control's knob page. Both sections share EuControl's single
/// 8-knob page, so touching a knob first switches the page (EQ or Dynamics). Knobs are matched to EuControl's slots by
/// label, so any plug-in works. The Sends page uses the same machinery (Bridge+Sends.swift).

public func knobMsg(_ kind: UInt8, _ group: UInt8, _ idx: UInt8, _ value: Int32) -> Bytes {
    var msg: Bytes = [knobLead, kind, group, idx, 0] + knobCtx + Bytes(repeating: 0, count: 8)
    msg.append(u32: UInt32(bitPattern: value))
    return msg
}

/// A knob's new position after `delta` detents (accelerated when encoderAccel), within 0...knobMax.
func knobTarget(_ start: Int, _ delta: Int) -> Int {
    max(0, min(knobMax, start + encoderStep * delta * (encoderAccel ? abs(delta) : 1)))
}

public func ringBit(_ position: Int) -> Int {
    ringCCWBit - Int((Double(max(0, min(knobMax, position)) * (ringLEDs - 1)) / Double(knobMax)).rounded(.toNearestOrEven))
}

private let eqBandLabel = ["LF": "lo", "LMF": "lo mid", "HMF": "hi mid", "HF": "hi"]
private let eqRole = ["q", "freq", "gain"]
private let pageSection: [UInt8: UInt8] = [pageEQ: eqSection, pageDynamics: dynSection]
private let freq = 1, gain = 2                    // indices into eqKnobs roles (Q, freq, gain)

public final class Sections {
    var send: (Bytes) -> Void = { _ in }
    var ring: (UInt8, UInt8, Int?) -> Void = { _, _, _ in }       // (section, addr_b, ring bit or nil)
    var text: (UInt8, UInt8, String) -> Void = { _, _, _ in }     // (section, cell, text)
    var led: (UInt8, UInt8, Bool) -> Void = { _, _, _ in }        // (section, addr_b, lit)
    var after: (Double, @escaping () -> Void) -> Void = { _, work in work() }
    var onUpdate: (Int) -> Void = { _ in }                         // a slot's name, value or position changed

    public private(set) var labels: [Int: String] = [:]           // slot -> knob name, lowercased for matching
    public private(set) var names: [Int: String] = [:]            // slot -> knob name as EuControl shows it
    public private(set) var values: [Int: String] = [:]
    public var positions: [Int: Int] = [:]                        // slot -> 0..999
    public var page: UInt8?
    var channelMode = false
    var touched: [Address: Int] = [:]                             // (section, addr_b) -> slot while touched
    private var held = Set<Address>()                             // physically held now (a touch can end during a page wait)
    public private(set) var pluginNames: [UInt8: String] = [:]   // section -> focused plug-in name
    var paramPage = 0                                     // the shown knob page's parameter page
    private var pageCounts: [UInt8: Int] = [:]                    // section -> its plug-in's parameter pages, once counted
    private var pageLabels: [UInt8: [[Int: String]]] = [:]        // section -> each parameter page's labels, from the count
    private var counting = false                                  // Page presses while counting are dropped
    private var readouts = 0                                      // only the latest "Pg n/m" hands back to the name
    var openPlugin: Int?                                          // Inserts page: the open insert slot (nil = slot list)
    var pluginPages: [String: [[Int: String]]] = [:]              // plug-in name -> its parameter pages' names
    var userMap: (String) -> [KnobRole: String]? = { _ in nil }   // the profile's map for a plug-in
    var cycled: [UInt8: String] = [:]                             // section -> insert chosen with Cycle (nil = EuControl's)
    static let displayCell: UInt8 = 0x00                          // S2: EQ value text at 1a/00, DYN at 1b/00

    // MARK: EuControl -> state
    func onLabel(_ sub: UInt8, _ group: UInt8, _ idx: UInt8, _ s: String) {
        let slot = Int(idx), trimmed = s.trimmingCharacters(in: .whitespaces)
        if sub == labelSubName && group == titleGroup, let section = pageSection[idx] {
            if pluginNames[section] != trimmed { (pageCounts[section], pageLabels[section]) = (nil, nil) }   // count again
            pluginNames[section] = trimmed
            showPluginName(section)
            return
        }
        guard group == knobGroup, slot < knobSlots else { return }
        if sub == labelSubName {
            (names[slot], labels[slot]) = (trimmed, trimmed.lowercased())
        } else if sub == labelSubValue {
            values[slot] = trimmed
            for (address, s) in touched where s == slot { text(address.a, Self.displayCell, fitValue(trimmed)) }
        }
        onUpdate(slot)
    }

    func onKnob(_ kind: UInt8, _ group: UInt8, _ idx: UInt8, _ value: Int32) {
        if kind == knobKindIn { onInState(group, idx, value != 0) }
        guard kind == knobKindPosition, group == knobGroup, !touched.values.contains(Int(idx)) else { return }
        positions[Int(idx)] = Int(value)          // (EuControl's reports lag our own target while a knob is turned)
        for c in controls(forSlot: Int(idx)) { ring(c.a, c.b, ringBit(Int(value))) }
        onUpdate(Int(idx))
    }

    /// EuControl's In state: per knob slot (8d 09 00 slot) and per page (8d 09 06 page), E11 15:10:53 / 15:11:13.
    private func onInState(_ group: UInt8, _ idx: UInt8, _ isIn: Bool) {
        if group == titleGroup, let section = pageSection[idx] {
            led(section, sectionBypass, !isIn)
        } else if group == knobGroup && page == pageEQ {
            for band in eqBands where findSlot(eqSection, eqKnobs[band]![gain]) == Int(idx) {   // In sits under gain
                led(eqSection, eqInButtons[band]!, isIn)
            }
        }
    }

    // MARK: mapping
    func eqTarget(_ b: UInt8) -> (band: String, role: String)? {
        for band in eqBands { if let i = eqKnobs[band]!.firstIndex(of: b) { return (band, eqRole[i]) } }
        return nil
    }

    /// The slot showing knob b's parameter, in the shown labels or another parameter page's.
    func findSlot(_ section: UInt8, _ b: UInt8, in table: [Int: String]? = nil) -> Int? {
        let labels = table ?? self.labels
        if section == eqSection, let (band, role) = eqTarget(b) {
            let prefix = eqBandLabel[band]!
            func slot(_ wanted: String) -> Int? {
                labels.keys.sorted().first { slot in
                    let name = labels[slot]!
                    guard name.hasPrefix(prefix + " ") else { return false }
                    let rest = name.dropFirst(prefix.count + 1)
                    if (prefix == "lo" || prefix == "hi") && rest.hasPrefix("mid") { return false }   // "lo freq" ≠ "lo mid freq"
                    return String(rest.split(separator: " ").first ?? "") == wanted
                }
            }
            // A band's Freq slot flips to Q with the knob's Select (E7; all four bands of EQuilibrium, L1), so without
            // a slot of its own a Q or Freq knob shares the other's.
            return slot(role) ?? (role == "gain" ? nil : slot(role == "q" ? "freq" : "q"))
        }
        if section == dynSection, let role = dynKnobs.first(where: { $0.value == b })?.key {
            return labels.filter { $0.value.contains(role) }.keys.min { (labels[$0]!.hasPrefix("c ") ? 0 : 1, $0) < (labels[$1]!.hasPrefix("c ") ? 0 : 1, $1) }
        }
        return nil
    }

    func controls(forSlot slot: Int) -> [Address] {
        let held = touched.filter { $0.value == slot }.map(\.key)
        if !held.isEmpty { return held }
        if page == pageEQ {               // a Lo/Hi Mid slot shows Freq or Q; only the matching knob's ring follows
            let showingQ = labels[slot]?.hasSuffix(" q") == true
            return eqBands.flatMap { eqKnobs[$0]! }.filter { findSlot(eqSection, $0) == slot && (eqTarget($0)!.role == "q") == showingQ }
                .map { Address(eqSection, $0) }
        }
        if page == pageDynamics { return dynKnobs.values.filter { findSlot(dynSection, $0) == slot }.map { Address(dynSection, $0) } }
        return []
    }

    /// New EuControl connection: it starts outside channel view with no page shown.
    func reset() {
        (page, channelMode) = (nil, false)
        labels.removeAll()
        names.removeAll()
        pluginNames.removeAll()
        pageCounts.removeAll()
        cycled.removeAll()
        pluginPages.removeAll()
        pageLabels.removeAll()
    }

    /// EuControl shows one knob page at a time; visit Dynamics then EQ so both sections show rings and plug-in names
    /// before they are touched. Only the page shown last keeps updating live.
    func prime() {
        guard touched.isEmpty else { return }
        page = nil
        show(pageDynamics) { [self] in
            page = nil
            show(pageEQ) {}
        }
    }

    // MARK: D-Command -> EuControl
    func show(_ newPage: UInt8, then done: @escaping () -> Void) {
        guard page != newPage else { return done() }
        if page == pageInserts { close() }               // leave EuControl's Inserts page on its slot list
        if !channelMode {
            send(knobMsg(knobKindEnterChannel, enterChannelGroup, 0, enterChannelValue))
            channelMode = true
        }
        tap(knobKindPush, pageGroup, newPage)
        (page, paramPage) = (newPage, 0)                  // showing a page resets its parameter page (live 2026-11-18)
        labels.removeAll()
        names.removeAll()
        after(labelWaitS) { [self] in
            Log.write(.info, "sections", "page \(newPage) -> labels \((0..<knobSlots).map { labels[$0] ?? "-" })")
            done()
        }
    }

    func ensurePage(_ section: UInt8, then done: @escaping () -> Void) { show(section == eqSection ? pageEQ : pageDynamics, then: done) }

    func touch(_ section: UInt8, _ b: UInt8, pressed: Bool) {
        let address = Address(section, b)
        guard pressed else {
            held.remove(address)
            if let slot = touched.removeValue(forKey: address) {
                send(knobMsg(knobKindTouch, knobGroup, UInt8(slot), 0))
                after(readoutHoldS) { [weak self] in self?.showPluginName(section) }
            }
            return
        }
        held.insert(address)
        if let plugin = cycled[section] { return touchMapped(section, b, address, only: plugin) }
        ensurePage(section) { [self] in
            guard held.contains(address) else { return }                // released while the page was switching
            guard let slot = findSlot(section, b) else {
                return locate(section, b) { [self] moved in
                    guard held.contains(address) else { return }
                    if moved && findSlot(section, b) != nil { return touch(section, b, pressed: true) }
                    touchMapped(section, b, address, only: nil)          // a plug-in map, through the Inserts page
                }
            }
            fixQMode(section, b, slot) { [self] in
                guard held.contains(address) else { return }
                let slot = findSlot(section, b) ?? slot
                touched[address] = slot
                send(knobMsg(knobKindTouch, knobGroup, UInt8(slot), 1))
                if let value = values[slot] { text(section, Self.displayCell, fitValue(value)) }
            }
        }
    }

    private func touchMapped(_ section: UInt8, _ b: UInt8, _ address: Address, only plugin: String?) {
        reachMapped(section, b, only: plugin) { [self] slot in
            guard let slot else {
                return Log.write(.info, "sections", String(format: "no EuControl knob or plug-in map for %02x/%02x", section, b))
            }
            guard held.contains(address) else { return }
            touched[address] = slot
            send(knobMsg(knobKindTouch, knobGroup, UInt8(slot), 1))
            if let value = values[slot] { text(section, Self.displayCell, fitValue(value)) }
        }
    }

    /// Idle section display = plug-in name (manual pp.64, 71); values only while a knob is touched.
    func showPluginName(_ section: UInt8) {
        if let name = cycled[section] ?? pluginNames[section], !touched.keys.contains(where: { $0.a == section }) {
            text(section, Self.displayCell, abbreviate(name))
        }
    }

    /// The section switches driven here (band In, Shape, Bypass, Page); the others are programmable main-unit switches.
    static func handles(_ section: UInt8, _ b: UInt8) -> Bool {
        (section == eqSection && (eqInButtons.values.contains(b) || eqModeButtons.values.contains(b)))
            || b == sectionBypass || sectionPageSwitch[section] == b || b == sectionCycleSwitch
    }

    /// EQ band In and shape, and the sections' Bypass: tap EuControl's In under that knob, or the page's In.
    func press(_ section: UInt8, _ b: UInt8) {
        let inBand = eqInButtons.first { $0.value == b }?.key, shapeBand = eqModeButtons.first { $0.value == b }?.key
        guard Self.handles(section, b) else { return }
        if sectionPageSwitch[section] == b { return nextParamPage(section) }
        if b == sectionCycleSwitch { return cycle(section) }
        ensurePage(section) { [self] in
            if section == eqSection, let band = inBand {
                if let slot = findSlot(section, eqKnobs[band]![gain]) { tap(knobKindIn, knobGroup, UInt8(slot)) }
            } else if section == eqSection, let band = shapeBand {   // shape = the In tap under the band's Freq slot
                if let slot = findSlot(section, eqKnobs[band]![freq]) { tap(knobKindIn, knobGroup, UInt8(slot)) }
            } else {
                tap(knobKindIn, titleGroup, 0)
            }
        }
    }

    // MARK: Page switch: the plug-in's next parameter page (8d 06), "Pg n/m" on the section display

    /// EuControl sends no page count; a page past the last shows page 0 again (live 2026-11-18), so the first press
    /// steps through until page 0's labels come back.
    private func nextParamPage(_ section: UInt8) {
        guard !counting else { return }
        ensurePage(section) { [self] in
            if let count = pageCounts[section] { return showParamPage(section, (paramPage + 1) % count) }
            count(section) { [self] count in showParamPage(section, 1 % count) }
        }
    }

    /// Show the parameter page holding knob b's parameter (a plug-in mapped over several pages, e.g. EQuilibrium);
    /// false if no page has it or it is already shown.
    private func locate(_ section: UInt8, _ b: UInt8, then done: @escaping (Bool) -> Void) {
        guard let pages = pageLabels[section] else {
            return counting ? done(false) : count(section) { [self] _ in locate(section, b, then: done) }
        }
        guard let p = pages.indices.first(where: { findSlot(section, b, in: pages[$0]) != nil }), p != paramPage else { return done(false) }
        requestParamPage(p) { done(true) }
    }

    /// Step through the parameter pages until page 0's labels return, keeping each page's labels.
    private func count(_ section: UInt8, then done: @escaping (Int) -> Void) {
        counting = true
        countPages(section, from: 1, firstPage: names, collected: [labels]) { [self] count in
            (pageCounts[section], counting) = (count, false)
            led(section, sectionPageSwitch[section]!, count > 1)      // lit when there is more than one page (p.66)
            done(count)
        }
    }

    private func countPages(_ section: UInt8, from page: Int, firstPage: [Int: String], collected: [[Int: String]],
                            done: @escaping (Int) -> Void) {
        let shown = self.page
        requestParamPage(page) { [self] in
            guard self.page == shown else { counting = false; return }   // another knob page took over: count next time
            if names == firstPage || page >= maxParamPages {
                if names == firstPage { paramPage = 0 }                   // EuControl is back on page 0
                pageLabels[section] = collected
                return done(page)
            }
            countPages(section, from: page + 1, firstPage: firstPage, collected: collected + [labels], done: done)
        }
    }

    func requestParamPage(_ page: Int, then done: @escaping () -> Void) {
        send(knobMsg(knobKindParamPage, knobGroup, 0, Int32(page)))
        paramPage = page
        after(labelWaitS, done)
    }

    private func showParamPage(_ section: UInt8, _ page: Int) {
        requestParamPage(page) { [self] in
            text(section, Self.displayCell, "Pg \(page + 1)/\(pageCounts[section] ?? 1)")
            readouts += 1
            let readout = readouts
            after(readoutHoldS) { [weak self] in if self?.readouts == readout { self?.showPluginName(section) } }
        }
    }

    func tap(_ kind: UInt8, _ group: UInt8, _ idx: UInt8) { for pressed: Int32 in [1, 0] { send(knobMsg(kind, group, idx, pressed)) } }

    /// A shared Freq/Q slot: flip it with the per-knob Select to match the touched knob.
    private func fixQMode(_ section: UInt8, _ b: UInt8, _ slot: Int, then done: @escaping () -> Void) {
        guard section == eqSection, let (_, role) = eqTarget(b), role != "gain",
              (role == "q") != (labels[slot]?.hasSuffix(" q") == true) else { return done() }
        tap(knobKindSelect, knobGroup, UInt8(slot))
        after(labelWaitS, done)
    }

    func turn(_ section: UInt8, _ b: UInt8, delta: Int) {
        guard let slot = touched[Address(section, b)] else { return }
        let target = knobTarget(positions[slot] ?? knobMax / 2, delta)
        positions[slot] = target
        send(knobMsg(knobKindValue, knobGroup, UInt8(slot), Int32(target)))
        ring(section, b, ringBit(target))
    }
}
