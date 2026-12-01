/// What every strip shows, computed in one place from what EuControl reported plus local state (bank position,
/// touched faders, blink phase, status message). Event handlers repaint just the part they changed (update);
/// paintAll repaints everything and runs on bank, renumbering, status changes and every syncRefreshS, so a path that
/// forgets a field is corrected within a second. UnitState only sends real changes, so a correct strip costs nothing.

let trackParams: [TrackAction: UInt32] = [.mute: paramMute, .solo: paramSolo, .select: paramSelect,
                                          .rec: paramRecEnable, .input: paramInputMonitor]
private let syncEveryTicks = max(1, Int((syncRefreshS / blinkHalfPeriodS).rounded()))

extension Bridge {
    typealias Part = (Strip, UInt32?) -> Void

    /// Repaint the given parts of the strip showing obj, if it is on the surface.
    func update(_ obj: UInt32, _ parts: Part...) {
        for strip in stripsFor(obj) { parts.forEach { $0(strip, obj) } }
    }

    func paint(_ strip: Strip) {
        if let slot = sendsSlot(strip) {
            paintLEDs(strip, nil)
            encoders.paint(strip, nil)
            paintSend(strip, slot)
            return
        }
        let obj = objectFor(strip)
        for part in [paintFader, paintLEDs, paintName, paintMeter, encoders.paint] { part(strip, obj) }
        if let slot = channelStrips().firstIndex(of: strip), sections.page == channelPage { paintChannel(strip, slot) }
    }

    public func paintAll() {
        hw.strips.forEach(paint)
        mainLEDs()
    }

    /// Every strip's LEDs: implied mutes and the blink phase depend on the whole session.
    func ledsAll() {
        for strip in hw.strips { paintLEDs(strip, objectFor(strip)) }
        mainLEDs()
    }

    func paintFader(_ strip: Strip, _ obj: UInt32?) {
        guard let value = obj.flatMap({ controls[$0]?[paramFader] }), !touched.contains(strip) else { return }   // unknown: leave it
        command(strip.unit) { $0.setFader(strip.index, euconToDcmd(value)) }
    }

    func paintLEDs(_ strip: Strip, _ obj: UInt32?) {
        let state = obj.flatMap { controls[$0] } ?? [:]
        var lit: [UInt8: Int] = [:]
        for (switchB, binding) in profile.strip {              // a switch lights for the state its action toggles
            guard case .track(let action)? = binding.actions[.press], let param = trackParams[action] else { continue }
            lit[switchB] = param == paramMute ? obj.map { mutes.muteLED($0, blinkOn: blinkOn) } ?? ledOff : (state[param] ?? 0) != 0 ? 1 : 0
        }
        let auto = obj.map { stripAutoLEDsLit(autoMode($0)) } ?? []
        for b in stripAutoLEDs { lit[b] = auto.contains(b) ? 1 : 0 }
        command(strip.unit) { st in lit.forEach { st.setLED(UInt8(strip.index), $0.key, $0.value) } }
    }

    /// Status message while there is no track data; else the fader's dB while touched (manual p.47), else the name.
    func paintName(_ strip: Strip, _ obj: UInt32?) {
        let text: String
        if let status {
            let i = hw.index(strip)
            text = i < status.count ? status[i] : ""
        } else if touched.contains(strip), let obj, let readout = faderTexts[obj] {
            text = fitValue(readout)
        } else {
            text = obj.flatMap { names[$0] }.map { abbreviate($0) } ?? ""
        }
        command(strip.unit) { $0.setText(UInt8(strip.index), nameCell, text) }
    }

    /// The two meter columns by preference. Defaults: stereo L/R; mono level left, gain reduction right (manual
    /// p.89/130). Where level and GR share a column (lr_gr) both light, as on a real meter.
    /// The peak bit per column: the top lit level segment, held peakHoldS unless a higher one comes (clip excluded).
    private func holdPeaks(_ strip: Strip, _ levels: [UInt32]) -> [UInt32] {
        let t = now()
        var held = peaks[strip] ?? Array(repeating: (0, 0), count: levels.count)
        for (i, word) in levels.enumerated() {
            let bars = word & ~(1 << UInt32(meterClipBit))
            let top: UInt32 = bars == 0 ? 0 : 1 << UInt32(31 - bars.leadingZeroBitCount)
            if top >= held[i].bit || t - held[i].at > peakHoldS { held[i] = (top, t) }
        }
        peaks[strip] = held
        return held.map(\.bit)
    }

    func paintMeter(_ strip: Strip, _ obj: UInt32?) {
        var words: MeterWords = (0, 0, 0, 0)
        if let obj {
            let prefs = profile.prefs, inputs = meterInputs[obj] ?? [:]
            let compact = prefs.meterRange == "compact", clip = (inputs[.clip] ?? 0) != 0
            func level(_ raw: Int) -> UInt32 { levelBits(raw, clip: clip, compact: compact) }
            let left = level(inputs[.left] ?? 0), right = level(inputs[.right] ?? 0)
            let gr = grBits(inputs[.gr] ?? grUnity, compact: compact)
            let columns: (UInt32, UInt32), levels: (UInt32, UInt32)   // levels: what the peak dots follow (0 = GR column)
            if let r = inputs[.right] {
                switch prefs.meterStereo {
                case "lr_gr": (columns, levels) = ((left | gr, right | gr), (left, right))
                case "sum_gr": let both = level(max(inputs[.left] ?? 0, r)); (columns, levels) = ((both, gr), (both, 0))
                default: (columns, levels) = ((left, right), (left, right))
                }
            } else {
                switch prefs.meterMono {
                case "level": (columns, levels) = ((left, left), (left, left))
                case "gr": (columns, levels) = ((gr, gr), (0, 0))
                default: (columns, levels) = ((left, gr), (left, 0))
                }
            }
            let held = holdPeaks(strip, [levels.0, levels.1])
            words = (columns.0, held[0], columns.1, held[1])
        }
        let frame = words
        command(strip.unit) { $0.setMeter(strip.index, frame) }
    }

    func mainLEDs() {
        let anySolo = !mutes.soloed.isEmpty                    // Solo Clear lights while anything is soloed
        mainLED(soloClear, anySolo)
        doToLEDs()
        let faderLEDsTaken = status != nil || sendsObj != nil  // idle and sends-on-faders light the Custom Fader LEDs
        for (address, binding) in profile.main where !(faderLEDsTaken && customFaderLEDs.contains(address)) {
            if case .layout(let n)? = binding.actions[.press] { mainLED(address, activeLayout == n) }   // lit while shown
        }
        globalAutoLEDs()
        softkeyDisplays()
    }

    // MARK: status and the periodic tick

    /// Called every statusRefreshS: the name cells show a status until EuControl delivers track data.
    public func refreshStatus() {
        let newStatus = !surface.ready ? statusWaitingEucon : names.isEmpty ? statusNoTracks : nil
        guard newStatus != status else { return }
        status = newStatus
        Log.write(.info, "bridge", "status: \(newStatus?.joined(separator: " ") ?? "track data")")
        let idle = newStatus != nil
        customFaderLEDsLit(idle)
        if newStatus == nil {
            setBankOffset(bankRange().0)                       // the first bank, right-justified if preferred
            sections.prime()
        }
        paintAll()
    }

    /// Called every blinkHalfPeriodS: software flash (solo-implied mutes, Write; no hardware flash is known) and the
    /// full repaint every syncRefreshS.
    public func tick() {
        ticks += 1
        let blinking = !mutes.soloed.isEmpty || writing() || doToLatched
        blinkOn = blinking ? !blinkOn : true
        if ticks % syncEveryTicks == 0 && status == nil {
            paintAll()
        } else if blinking {
            ledsAll()
        }
    }
}
