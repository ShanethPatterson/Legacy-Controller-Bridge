/// D-Command input -> actions: console event dispatch, the main-unit and strip-template bindings with their gestures,
/// Do to All / Selected ganging, soft keys by label, and automation (bridge/bridge.py, bridge/automation.py).

private let gangParams: Set<UInt32> = [paramMute, paramSolo, paramRecEnable, paramInputMonitor]

extension Bridge {
    // MARK: - D-Command -> EUCON

    public func fromConsole(_ event: Event) {
        switch event {
        case .fader(let unit, let index, let position):
            // The motor returns to its last target on release, so follow the hand like PT does (S7 echo).
            let strip = Strip(unit, index)
            if resetStrips.contains(strip) { return }               // the hand would undo an Option + touch reset
            command(unit) { $0.setFader(index, position) }
            if let slot = sendsSlot(strip) { return sendsMove(slot, position) }
            guard let obj = objectFor(strip), surface.ready else { return }
            let value = dcmdToEucon(position)
            // What we sent is the fader's state until EuControl reports otherwise; without this the periodic repaint
            // could pull the motor back to the pre-move value if EuControl does not echo our own moves.
            controls[obj, default: [:]][paramFader] = value
            surface.sendControl(obj, paramFader, Int32(value))
        case .encoder(let unit, let a, let b, let delta):
            let inSection = unit == hw.main && [eqSection, dynSection].contains(a)
            if inSection && isSectionKnob(a, b) {
                sections.turn(a, b, delta: delta)
            } else if let slot = channelSlot(Strip(unit, Int(a)), b) {
                channelTurn(slot, delta)
            } else if stripKnobRows.contains(b) && Int(a) < hw.stripsOn(unit) {
                encoders.turn(Strip(unit, Int(a)), row: b, delta: delta)
            }
        case .switch(let unit, let a, let b, let pressed):
            let inSection = unit == hw.main && [eqSection, dynSection].contains(a)
            if inSection && isSectionKnob(a, b) {
                sections.touch(a, b, pressed: pressed)
            } else if let slot = channelSlot(Strip(unit, Int(a)), b) {
                channelTouch(slot, pressed)
            } else if stripKnobRows.contains(b) && Int(a) < hw.stripsOn(unit) {
                encoders.touch(Strip(unit, Int(a)), row: b, pressed: pressed)
            } else if inSection && Sections.handles(a, b) {
                if pressed && surface.ready { sections.press(a, b) }
            } else if !(unit == hw.main && mainSwitch(Address(a, b), pressed: pressed)) {
                stripSwitch(event)
            }
        }
    }

    private func stripSwitch(_ event: Event) {
        guard case .switch(let unit, let a, let b, let pressed) = event else { return }
        let strip = Strip(unit, Int(a))
        if [encoderSelUpper, encoderBMPUpper].contains(b), let slot = channelSlot(strip, stripKnobUpper) {
            if pressed { channelSwitch(slot, b) }
            return
        }
        if b == faderTouchB && Int(a) < hw.stripsOn(unit) {
            if pressed { touched.insert(strip) } else { touched.remove(strip) }
            if let slot = sendsSlot(strip) { return sendsTouch(slot, pressed) }
            guard let obj = objectFor(strip) else { return }
            if !pressed && resetStrips.remove(strip) != nil { update(obj, paintFader) }   // motor to the reset value
            if pressed { update(obj, paintName) } else { after(readoutHoldS) { [unowned self] in update(obj, paintName) } }
            guard surface.ready else { return }
            surface.sendControl(obj, paramFaderTouch, pressed ? 1 : 0)
            if pressed && held.contains("modifier.option") {        // Option + touch: fader to 0 dB (E5 reset)
                surface.sendControl(obj, paramReset, 0, flags: controlFlagsZero)
                resetStrips.insert(strip)
                Log.write(.info, "bridge", "Option + touch: reset \(names[obj] ?? "?") to 0 dB")
            }
        } else if Int(a) < hw.stripsOn(unit), let binding = profile.strip[b] {
            if binding.usesGestures {
                stripGestures.feed(StripSwitch(strip: strip, switchB: b), pressed: pressed, binding: binding)
            } else if pressed, let action = binding.actions[.press] {
                stripAction(action, strip)
            }
        }
    }

    func fireStripGesture(_ key: StripSwitch, _ gesture: PressGesture) {
        if let action = profile.strip[key.switchB]?.actions[gesture] { stripAction(action, key.strip) }
    }

    /// A strip-template action on that strip's track; any other action works as on the main unit.
    func stripAction(_ action: Action, _ strip: Strip) {
        guard case .track(let track) = action else { return tap(action, Address(UInt8(strip.index), 0)) }
        if track == .sendsOnFaders, let current = sendsObj { return toggleSends(current) }   // from any strip: back
        if [.folderSpill, .groupSpill].contains(track), layout != nil, activeLayout == nil { return endSpill() }
        guard let obj = objectFor(strip), surface.ready else { return }
        if track == .select && doTo["set_to_default"] != nil { return resetVolume(obj) }
        switch track {
        case .sendsOnFaders: toggleSends(obj)
        case .folderSpill: folderSpill(obj)
        case .groupSpill: groupSpill(obj)
        case .folderOpen: surface.sendControl(obj, paramFolderOpen, 1, flags: controlFlagsZero)
        case .automation, .trim: stripAutoSwitch(obj, trim: track == .trim, backward: held.contains("modifier.shift"))
        default:
            let param = trackParams[track]!
            if param == paramMute { mutes.mutePressed(obj) }
            tapStripSwitch(obj, param)
        }
    }

    /// Tap one track's switch, or with Do to All/Selected (Option, Option+Shift) set every target track to the state
    /// the pressed track is toggling to.
    private func tapStripSwitch(_ obj: UInt32, _ param: UInt32) {
        let scope = gangParams.contains(param) ? takeScope() : nil
        let wanted = (controls[obj]?[param] ?? 0) == 0
        for o in scope.map(scopeObjects) ?? [obj] where o == obj || ((controls[o]?[param] ?? 0) != 0) != wanted {
            surface.sendControl(o, param, param == paramSelect ? selectValue() : 1, flags: controlFlagsTap[param]!)
        }
    }

    /// Shift + Select extends the selection, Cmd + Select adds or removes the track (D-Command Guide p.109).
    private func selectValue() -> Int32 {
        held.contains("modifier.shift") ? selectRangeValue : held.contains("modifier.cmd") ? selectAddValue : selectTapValue
    }

    /// "all", "selected" or nil, from Do to All/Selected or the Pro Tools Option / Option+Shift convention.
    func scope() -> String? {
        let option = held.contains("modifier.option"), shift = held.contains("modifier.shift")
        if doTo["do_to_all"] != nil || (option && !shift) { return "all" }
        if doTo["do_to_selected"] != nil || (option && shift) { return "selected" }
        return nil
    }

    /// The scope for an operation about to run: spends a single-pressed Do To.
    func takeScope() -> String? {
        let scope = scope()
        if scope != nil { doToUsed(scopeNames) }
        return scope
    }

    func scopeObjects(_ scope: String) -> [UInt32] {
        let objects = surface.trackObjects.sorted { $0.key < $1.key }.map(\.value)
        return scope == "all" ? objects : objects.filter { (controls[$0]?[paramSelect] ?? 0) != 0 }
    }

    /// A main-unit switch with a binding; false if it has none (then it is a strip switch).
    private func mainSwitch(_ address: Address, pressed: Bool) -> Bool {
        if let page = layoutMenuPage, address.a == softkeyPanel, let i = consoleFuncKeys.firstIndex(of: address.b) {
            let n = page * consoleFuncKeys.count + i + 1
            if pressed && profile.layouts.indices.contains(n - 1) { recallLayout(activeLayout == n ? nil : n) }
            return true
        }
        guard let binding = profile.main[address] else { return false }
        if binding.usesGestures {
            gestures.feed(address, pressed: pressed, binding: binding)
        } else if let action = binding.actions[.press] {
            runAction(action, pressed: pressed, address: address)
        }
        return true
    }

    func fireGesture(_ address: Address, _ gesture: PressGesture) {
        if let action = profile.main[address]?.actions[gesture] { tap(action, address) }
    }

    func tap(_ action: Action, _ address: Address) {
        runAction(action, pressed: true, address: address)
        runAction(action, pressed: false, address: address)
    }

    func runAction(_ action: Action, pressed: Bool, address: Address) {
        switch action {
        case .held(let name) where doToNames[name] != nil:
            doToSwitch(name, pressed: pressed)
        case .held(let name):
            if pressed { held.insert(name) } else { held.remove(name) }
        case .softkey, .softkeyLabel:                            // EuControl soft key: press and release
            if let key = softkeyFor(action) { surface.sendSoftkey(key, pressed: pressed) }
        case .transportHold(let button):                         // Rewind / FF run while held
            surface.sendTransport(button, value: pressed ? 1 : 0)
        case _ where !pressed:
            break
        case .bank(let step), .nudge(let step):
            flash(address)
            if case .bank = action { bank(step * bankStrips.count) } else { bank(step) }
        case .layout(let n):
            recallLayout(activeLayout == n ? nil : n)
        case .layoutStore(let n):
            storeLayout(n)
        case .softkeyPage(let n):
            surface.selectSoftkeyPage(UInt32(n - 1))
        case .channel(let page):
            toggleChannel(page)
            mainLED(address, channelPage == page)
        case .channelBack:
            channelBack()
        case .channelConfig:
            channelConfig()
        case .layoutMenu:                                        // on, next six layouts, …, off
            let pages = (profile.layouts.count + consoleFuncKeys.count - 1) / consoleFuncKeys.count
            layoutMenuPage = layoutMenuPage.map { $0 + 1 < pages ? $0 + 1 : nil } ?? (pages > 0 ? 0 : nil)
            mainLED(address, layoutMenuPage != nil)
            if layoutMenuPage == nil { consoleFuncKeys.forEach { mainLED(Address(softkeyPanel, $0), false) } }
            softkeyDisplays()
        case _ where !surface.ready:
            break
        case .transport(let button):
            surface.sendTransport(button)
        case .automation(let mode):
            globalAutoMode(mode)
        case .automationTrim:
            globalAutoMode(nil)
        case .soloClear:
            for obj in mutes.soloed.sorted() { surface.sendControl(obj, paramSolo, 1, flags: controlFlagsTap[paramSolo]!) }
        case .track:
            break                                                // strip-template actions need a strip
        }
    }

    private func flash(_ address: Address) {
        mainLED(address, true)
        after(flashS) { [unowned self] in mainLED(address, false) }
    }

    // MARK: - EuControl soft keys by label: press the key showing that label, light the switch while it is lit

    func softkeyFor(_ action: Action) -> SoftKey? {
        switch action {
        case .softkey(let key): key
        case .softkeyLabel(let label): surface.softkeys.find(label)
        default: nil
        }
    }

    /// The soft key display's bottom row names what each Func soft key below it does: the EuControl key's label
    /// (Mem Loc names, commands), else the action's name.
    func softkeyDisplays() {
        if let page = layoutMenuPage { return layoutMenuDisplays(page) }
        let cells = consoleFuncKeys.map { b -> String in
            guard let action = profile.main[Address(softkeyPanel, b)]?.actions[.press] else { return "" }
            if let key = softkeyFor(action) { return abbreviate(surface.softkeys.labels[key] ?? "") }
            return ""
        }
        command(hw.main) { st in zip(softkeyDisplayBottom, cells).forEach { st.setText($0.a, $0.b, $1) } }
    }

    /// Layouts menu: each Func key's display names its layout, lit while that layout is shown.
    private func layoutMenuDisplays(_ page: Int) {
        let slots = consoleFuncKeys.indices.map { page * consoleFuncKeys.count + $0 }
        let cells = slots.map { profile.layouts.indices.contains($0) ? abbreviate(profile.layouts[$0].name) : "" }
        command(hw.main) { st in zip(softkeyDisplayBottom, cells).forEach { st.setText($0.a, $0.b, $1) } }
        for (b, n) in zip(consoleFuncKeys, slots) { mainLED(Address(softkeyPanel, b), activeLayout == n + 1) }
    }

    func softkeyLEDs() {
        for (address, binding) in profile.main {
            if case .softkeyLabel(let label)? = binding.actions[.press] {
                let on = surface.softkeys.lit(label)
                mainLED(address, on)
            }
        }
        softkeyDisplays()
    }

    // MARK: - Automation: strip and global mode switches -> param 20, and the strip and global mode LEDs

    func autoMode(_ obj: UInt32?) -> Int { obj.flatMap { controls[$0]?[paramAutomation] } ?? autoCycle.last! }

    func writing() -> Bool { surface.trackObjects.values.contains { autoMode($0) & ~autoTrimBit == autoWrite } }

    /// The strip auto switch steps Read -> Touch -> Latch -> Write -> Off (Shift: backward), keeping Trim.
    static func nextAuto(_ mode: Int, backward: Bool = false) -> Int {
        let base = mode & ~autoTrimBit
        let step = autoCycle.firstIndex(of: base).map { autoCycle[($0 + (backward ? -1 : 1) + autoCycle.count) % autoCycle.count] }
        return (step ?? autoCycle[0]) | (mode & autoTrimBit)
    }

    private func setAuto(_ obj: UInt32, _ mode: Int) {
        surface.sendControl(obj, paramAutomation, Int32(mode), flags: controlFlagsAutomation)
    }

    private func stripAutoSwitch(_ obj: UInt32, trim: Bool, backward: Bool) {
        let mode = autoMode(obj)
        setAuto(obj, trim ? mode ^ autoTrimBit : Self.nextAuto(mode, backward: backward))
    }

    /// A global auto-mode switch (mode) or the Trim switch (nil): the selected tracks, or all with Do to All/Option.
    private func globalAutoMode(_ mode: Int?) {
        for obj in scopeObjects(takeScope() == "all" ? "all" : "selected") {
            let current = autoMode(obj)
            setAuto(obj, mode.map { $0 | (current & autoTrimBit) } ?? current ^ autoTrimBit)
        }
    }

    func stripAutoLEDsLit(_ mode: Int) -> Set<UInt8> {
        var lit = Set(autoModeLEDs[mode & ~autoTrimBit] ?? [])
        if !blinkOn { lit.remove(stripAutoLEDWrite) }            // Write flashes, as in Pro Tools
        if mode & autoTrimBit != 0 { lit.insert(stripAutoLEDTrim) }
        return lit
    }

    /// The main unit's mode LEDs show the focused track.
    func globalAutoLEDs() {
        let mode = focusObj.map(autoMode) ?? autoOff, base = mode & ~autoTrimBit
        var on = Set(globalAutoModes.filter { $0.value == base || (base == autoTouchLatch && [autoTouch, autoLatch].contains($0.value)) }.keys)
        if base == autoWrite && !blinkOn { on = [] }
        if mode & autoTrimBit != 0 { on.insert(globalAutoTrim) }
        let leds = (Array(globalAutoModes.keys) + [globalAutoTrim]).map { ($0, on.contains($0)) }
        command(hw.main) { st in
            for (a, lit) in leds {
                st.setLED(a.a, a.b, lit)
                st.setLED(globalLEDMirror, a.b, lit)
            }
        }
    }
}
