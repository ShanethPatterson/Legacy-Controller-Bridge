/// The coordinator: D-Command events <-> the emulated Avid Control's EUCON traffic (bridge/bridge.py).
///   D-Command fader touch + move  -> EUCON touch (param 12) + fader value (param 9) for that strip's track
///   EuControl fader value         -> D-Command motor, unless that fader is being touched
///   Strip switches                -> EUCON taps; EuControl's state -> the switch LEDs
/// Rendering, actions, sends and folders live in the Bridge+*.swift extensions. Confined to the engine queue.


public final class Bridge: @unchecked Sendable {
    public let hw: Hardware
    public let surface: EuconSurface
    /// Changing it takes effect at once (the console repaints); units need a restart (Hardware is fixed).
    public var profile: Profile { didSet { paintAll() } }
    let schedule: Schedule
    var worker: (String, @escaping (UnitState) -> Void) -> Void   // ConsoleWorker.command, or a test's in-memory units

    // EuControl's state, per object (ids are per connection)
    var names: [UInt32: String] = [:]                   // may arrive before the track number
    var faderTexts: [UInt32: String] = [:]
    var controls: [UInt32: [UInt32: Int]] = [:]         // object -> param -> last value
    var meterInputs: [UInt32: [MeterKind: Int]] = [:]
    var containerMetered = Set<UInt32>()                // objects with 9a 01 level records (all but Master)
    var mutes = MuteSolo()
    var focusObj: UInt32?                               // track shown in the EQ/DYN sections (param 17)

    // Local state
    var touched = Set<Strip>()
    var resetStrips = Set<Strip>()                      // Option + touch reset: console moves ignored until release
    var held = Set<String>()                            // held modifiers
    var doTo: [String: DoToMode] = [:]                  // Do to All / Selected (Bridge+DoTo)
    var doToSwallowRelease = Set<String>()
    var bankOffset = 0                                  // tracks scrolled off the left edge
    var layout: [UInt32?]?                              // explicit strip -> object (nil = blank): a layout or folder spill
    var activeLayout: Int?                              // the recalled custom layout (1-based), if any
    var spillOpenedFolder: UInt32?                      // closed folder a spill opened: closed again on return
    var layoutPage = 0                                  // its page while longer than the surface
    /// The bridge changed its own profile (a layout stored from the console): the app keeps its copy current.
    public var onProfileChange: (Profile) -> Void = { _ in }
    var sendsObj: UInt32?                               // the track whose sends are on the faders
    var status: [String]? = statusWaitingEucon          // message on the name cells while there is no track data
    var blinkOn = true
    var ticks = 0
    var renumberPending = false
    var channelPage: UInt8?                             // Channel mode: the knob page on the main unit's upper encoders
    var channelTouched = Set<Int>()
    var layoutMenuPage: Int?
    var peaks: [Strip: [(bit: UInt32, at: Double)]] = [:]   // per strip, left / right column: held peak bit
    var now: () -> Double = monotonic                   // injectable for tests                            // Layouts menu on the Func soft keys: its page, nil = off
    let sections = Sections()
    let encoders = StripEncoders()
    lazy var gestures = Gestures<Address>(schedule: schedule) { [unowned self] in fireGesture($0, $1) }
    lazy var stripGestures = Gestures<StripSwitch>(schedule: schedule) { [unowned self] in fireStripGesture($0, $1) }
    var transportLEDs: [UInt8: Address] { Dictionary(profile.main.compactMap { address, binding in
        switch binding.actions[.press] {
        case .transport(let b)?, .transportHold(let b)?: (b, address)
        default: nil
        }
    }, uniquingKeysWith: { a, _ in a }) }

    struct StripSwitch: Hashable { let strip: Strip, switchB: UInt8 }

    /// What the app shows about the session; read on the engine queue.
    public struct Snapshot: Equatable, Sendable {
        public var connected = false, tracks = 0, softkeyLabels: [String] = [], trackNames: [String] = []
        public var trackColors: [String: Int] = [:], trackTypes: [String: Int] = [:]   // track name -> param 27 / 50
        public var pluginParameters: [String: [String]] = [:]   // plug-ins read from the Inserts page -> their parameters
        public init() {}
    }

    public var snapshot: Snapshot {
        var s = Snapshot()
        let objects = surface.trackObjects.sorted { $0.key < $1.key }.map(\.value)
        (s.connected, s.tracks) = (surface.ready, objects.count)
        s.softkeyLabels = Array(Set(surface.softkeys.labels.values.filter { !$0.isEmpty })).sorted()
        s.trackNames = objects.compactMap { names[$0] }
        s.pluginParameters = sections.pluginPages.mapValues { pages in pages.flatMap { p in p.keys.sorted().map { p[$0]! } }.filter { !$0.isEmpty } }
        for obj in objects {
            guard let name = names[obj] else { continue }
            s.trackColors[name] = controls[obj]?[paramTrackColor]
            s.trackTypes[name] = controls[obj]?[paramTrackType]
        }
        return s
    }

    public init(surface: EuconSurface, profile: Profile = Profile(), hardware: Hardware, schedule: @escaping Schedule,
                worker: @escaping (String, @escaping (UnitState) -> Void) -> Void) {
        (self.surface, self.profile, self.hw, self.schedule, self.worker) = (surface, profile, hardware, schedule, worker)
        wireSections()
        wireEncoders()
        wireSurface()
    }

    /// Queue a change to a unit's desired state (applied on the console thread); no-op for a unit not fitted.
    func command(_ unit: String?, _ fn: @escaping (UnitState) -> Void) {
        if let unit, hw.units.contains(unit) { worker(unit, fn) }
    }

    func mainLED(_ address: Address, _ on: Bool) { command(hw.main) { $0.setLED(address.a, address.b, on) } }

    func customFaderLEDsLit(_ on: Bool) { command(hw.main) { st in customFaderLEDs.forEach { st.setLED($0.a, $0.b, on) } } }

    func after(_ seconds: Double, _ work: @escaping () -> Void) { _ = schedule(seconds, work) }

    private func wireSections() {
        sections.send = { [unowned self] in surface.sendRaw($0) }
        sections.ring = { [unowned self] a, b, bit in command(hw.main) { $0.setRing(a, b, bit) } }
        sections.text = { [unowned self] a, cell, s in command(hw.main) { $0.setText(a, cell, s) } }
        sections.led = { [unowned self] a, b, lit in mainLED(Address(a, b), lit) }
        sections.userMap = { [unowned self] in profile.pluginMaps[$0] }
        sections.after = { [unowned self] in after($0, $1) }
        sections.onUpdate = { [unowned self] in sendsUpdated($0); channelUpdated($0) }
    }

    private func wireEncoders() {
        encoders.sendControl = { [unowned self] obj, param, value, flags in surface.sendControl(obj, param, value, flags: flags) }
        encoders.command = { [unowned self] in command($0, $1) }
        encoders.objectFor = { [unowned self] in objectFor($0) }
        encoders.stripsFor = { [unowned self] in stripsFor($0) }
        encoders.reserved = { [unowned self] in channelStrips().contains($0) ? [stripKnobUpper] : [] }
    }

    private func wireSurface() {
        surface.onControl = { [unowned self] in fromEucon($0, $1, Int($2)) }
        surface.onText = { [unowned self] in textFromEucon($0, $1, $2) }
        surface.onLabel = { [unowned self] in sections.onLabel($0, $1, $2, $3) }
        surface.onKnob = { [unowned self] in sections.onKnob($0, $1, $2, $3) }
        surface.onMeter = { [unowned self] in meterFromEucon($0) }
        surface.onSessionStart = { [unowned self] in forgetObjects() }
        surface.onTracksRemoved = { [unowned self] in tracksRemoved($0) }
        surface.onSoftkeys = { [unowned self] in softkeyLEDs() }
        surface.onTransport = { [unowned self] button, state in
            if let a = transportLEDs[button] { mainLED(a, state != 0) }
        }
        surface.onCounter = { [unowned self] which, s in
            if which == counterShown, let led = counterModeLED[which] {
                command(hw.main) { $0.setCounter(s); $0.setLED(led.a, led.b, true) }
            }
        }
        surface.onApp = { Log.write(.info, "bridge", "EuControl focused application: \($0)") }
    }

    // MARK: - strip <-> track (the bridge scrolls its map; EuControl streams every track)

    /// The strips that bank, page layouts and show spills: all, or all but the focus strip (pref focus_strip).
    var bankStrips: [Strip] { focusStrip == nil ? hw.strips : Array(hw.strips.dropLast()) }

    /// The last strip, showing the focused track wherever the bank is (D-Command FCStrp, Dock attention fader).
    var focusStrip: Strip? { profile.prefs.focusStrip == "on" && hw.strips.count > 1 ? hw.strips.last : nil }

    /// The track on a strip; none while the strip shows a send.
    func objectFor(_ strip: Strip) -> UInt32? {
        guard sendsSlot(strip) == nil else { return nil }
        if strip == focusStrip { return focusObj }
        guard let i = bankStrips.firstIndex(of: strip) else { return nil }
        if let layout, case let j = i + layoutPage * bankStrips.count { return j < layout.count ? layout[j] : nil }
        return surface.trackObjects[i + 1 + bankOffset]
    }

    func trackFor(_ obj: UInt32) -> Int? { surface.trackObjects.first { $0.value == obj }?.key }

    /// The strips showing a track: its bank or layout strip, and the focus strip while it is focused.
    func stripsFor(_ obj: UInt32) -> [Strip] {
        let strips = bankStrips, i: Int?
        if let layout {
            let page = layoutPage * strips.count
            i = layout.dropFirst(page).prefix(strips.count).firstIndex(of: obj).map { $0 - page }
        } else {
            i = trackFor(obj).map { $0 - 1 - bankOffset }
        }
        let banked = i.flatMap { strips.indices.contains($0) ? strips[$0] : nil }
        return ([banked] + [obj == focusObj ? focusStrip : nil]).compactMap { $0 }.filter { sendsSlot($0) == nil }
    }

    /// Lowest and highest strip offset. Right-justified, a session smaller than the surface ends on the last strip
    /// (offset < 0 leaves the first strips empty); a bigger one banks as usual.
    func bankRange() -> (Int, Int) {
        let spare = (surface.trackObjects.keys.max() ?? 0) - bankStrips.count
        let lowest = profile.prefs.bankAlign == "right" ? min(0, spare) : 0
        return (lowest, max(lowest, spare))
    }

    func bank(_ step: Int) {
        if let layout, activeLayout != nil {                  // a layout pages instead of banking
            let pages = max(1, (layout.count + bankStrips.count - 1) / bankStrips.count)
            let page = max(0, min(pages - 1, layoutPage + step.signum()))
            if page != layoutPage { layoutPage = page; paintAll() }
            return
        }
        let (lowest, highest) = bankRange()
        setBankOffset(max(lowest, min(bankOffset + step, highest)))
    }

    func setBankOffset(_ offset: Int) {
        guard offset != bankOffset, touched.isEmpty else { return }
        bankOffset = offset
        Log.write(.info, "bridge", "bank: strip 1 now shows track \(offset + 1)")
        paintAll()
    }

    func setLayout(_ newLayout: [UInt32?]?) {
        layout = newLayout
        paintAll()
    }

    // MARK: - EUCON -> D-Command

    func fromEucon(_ obj: UInt32, _ param: UInt32, _ value: Int) {
        if param == paramFocusTrack { focusChanged(obj, value != 0) }
        controls[obj, default: [:]][param] = value
        encoders.onControl(obj, param, value)
        switch param {
        case paramMute, paramSolo:       // every track, on screen or not: implied mutes and Solo Clear need the session
            if param == paramMute { mutes.updateMute(obj, value != 0) } else { mutes.updateSolo(obj, value != 0) }
            ledsAll()
        case paramAutomation:
            update(obj, paintLEDs)
            globalAutoLEDs()
        case _ where trackParams.values.contains(param):
            update(obj, paintLEDs)
        case paramFader:
            update(obj, paintFader)
        case paramTrackColor, paramTrackType where activeLayout.map({ profile.layouts[$0 - 1].rule != nil }) == true:
            scheduleResync()                               // a colour / type layout gains or loses the track
        default:
            break
        }
    }

    /// EuControl sets param 17 on the newly focused track; it need not clear the old one, so compare with ours.
    func focusChanged(_ obj: UInt32, _ focused: Bool) {
        if focused && obj != focusObj {
            focusObj = obj
            sections.cycled.removeAll()                    // Cycle picks among this track's inserts
            if status == nil { sections.prime() }          // EQ/DYN now follow this track
            if profile.prefs.followFocus == "on", layout == nil, stripsFor(obj).allSatisfy({ $0 == focusStrip }), let track = trackFor(obj) {
                bank(track - 1 - bankOffset)               // bring it onto the surface (first strip, clamped)
            }
        } else if !focused && obj == focusObj {
            focusObj = nil
        }
        pushSectionMeters()
        globalAutoLEDs()
    }

    func textFromEucon(_ obj: UInt32, _ param: UInt32, _ text: String) {
        encoders.onText(obj, param, text)
        if param == paramTrackName { names[obj] = text }
        if param == paramFaderText { faderTexts[obj] = text }
        if status == nil && (param == paramTrackNumber || (param == paramTrackName && activeLayout != nil)) {
            // Strip -> object changed for every shifted (or, in a layout, renamed) track; repaint after the burst.
            scheduleResync()
        } else if [paramTrackName, paramTrackNumber, paramFaderText].contains(param) {
            update(obj, paintName)
        }
    }

    func meterFromEucon(_ sample: MeterSample) {
        switch sample.kind {
        case .left, .right: containerMetered.insert(sample.object)
        case .stream:                              // only for tracks EuControl sends no 9a records for (Master)
            guard !containerMetered.contains(sample.object) else { return }
            if meterInputs[sample.object]?[.left] == sample.value { return }
            meterInputs[sample.object, default: [:]][.left] = sample.value
            meterInputs[sample.object, default: [:]][.right] = sample.value
            return update(sample.object, paintMeter)
        default: break
        }
        meterInputs[sample.object, default: [:]][sample.kind] = sample.value
        if sample.object == focusObj { pushSectionMeters() }
        update(sample.object, paintMeter)
    }

    func pushSectionMeters() {
        let inputs = focusObj.flatMap { meterInputs[$0] } ?? [:]
        let output = sectionOutputBits(max(inputs[.left] ?? 0, inputs[.right] ?? 0))
        let word = sectionGRBits(inputs[.gr]) | output
        command(hw.main) { $0.setSectionMeters(eqBits: output, dynWord: word) }
    }

    /// EuControl assigns new object ids per connection, so cached per-object state is stale.
    func forgetObjects() {
        names.removeAll()
        faderTexts.removeAll()
        controls.removeAll()
        meterInputs.removeAll()
        mutes = MuteSolo()
        encoders.clear()
        sections.reset()
        (sendsObj, focusObj) = (nil, nil)                  // old ids; a layout re-resolves once names arrive
        layout = activeLayout.flatMap(resolveLayout)
    }

    /// One resync after a burst of changes.
    func scheduleResync() {
        guard !renumberPending else { return }
        renumberPending = true
        after(renumberRepaintS) { [unowned self] in
            renumberPending = false
            resync()
        }
    }

    /// The session's tracks changed (renumbered, renamed, removed): re-resolve the layout, re-clamp the bank, repaint.
    func resync() {
        if let n = activeLayout { layout = resolveLayout(n) }
        bank(0)
        paintAll()
    }

    func tracksRemoved(_ objs: [UInt32]) {
        for obj in objs {
            (names[obj], faderTexts[obj], controls[obj], meterInputs[obj]) = (nil, nil, nil, nil)
            mutes.forget(obj)                              // a deleted soloed track must not keep Solo Clear lit
        }
        resync()
    }

    /// Frontmost application on the soft key display's top row, one word per 6-char cell.
    public func showFrontApp(_ name: String) {
        let words = appNamePlaceholders.contains(name) ? [] : name.split(separator: " ").map(String.init)
        let cells = (words.map { String($0.prefix(textCellChars)) } + Array(repeating: "", count: softkeyDisplayTop.count))
            .prefix(softkeyDisplayTop.count)
        Log.write(.info, "bridge", "front application: \(name)")
        command(hw.main) { st in zip(softkeyDisplayTop, cells).forEach { st.setText($0.a, $0.b, $1) } }
    }
}
