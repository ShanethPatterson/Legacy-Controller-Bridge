/// Sends on faders: one track's sends a–h (EuControl's Sends page for the focused track, E10/S2) on the eight faders
/// at one end of the surface, names on their displays and the Custom Fader LEDs lit while it lasts. And folder spill:
/// the folder and its members side by side at the same end (bridge/sends.py, bridge/bridge.py folder_spill).

extension Bridge {
    func sendsStrips() -> [Strip] {
        guard sendsObj != nil else { return [] }
        return profile.prefs.sendsAlign == "right" ? Array(hw.strips.suffix(knobSlots)) : Array(hw.strips.prefix(knobSlots))
    }

    func sendsSlot(_ strip: Strip) -> Int? { sendsStrips().firstIndex(of: strip) }

    func toggleSends(_ obj: UInt32) {
        if sendsObj == obj {
            sendsObj = nil
            sections.page = nil
            sections.prime()                                   // EQ/DYN take the knob page back
            sendsChanged()
            return
        }
        if focusObj != obj {                                   // the Sends page shows the focused track
            surface.sendControl(obj, paramSelect, selectTapValue, flags: controlFlagsTap[paramSelect]!)
        }
        sendsObj = obj
        sections.show(pageSends) {}
        sendsChanged()
    }

    private func sendsChanged() {
        let on = sendsObj != nil
        command(hw.main) { st in customFaderLEDs.forEach { st.setLED($0.a, $0.b, on) } }
        paintAll()
    }

    func paintSend(_ strip: Strip, _ slot: Int) {
        let name = abbreviate(sections.names[slot] ?? ""), position = sections.positions[slot]
        let isTouched = touched.contains(strip)
        command(strip.unit) { st in
            st.setText(UInt8(strip.index), nameCell, name)
            if let position, !isTouched { st.setFader(strip.index, sendToDcmd(position)) }
            st.setMeter(strip.index, (0, 0, 0, 0))
        }
    }

    func sendsUpdated(_ slot: Int) {
        let strips = sendsStrips()
        if slot < strips.count { paintSend(strips[slot], slot) }
    }

    func sendsTouch(_ slot: Int, _ pressed: Bool) { surface.sendRaw(knobMsg(knobKindTouch, knobGroup, UInt8(slot), pressed ? 1 : 0)) }

    func sendsMove(_ slot: Int, _ position: Int) {
        let send = { [unowned self] in
            let value = dcmdToSend(position)
            sections.positions[slot] = value
            surface.sendRaw(knobMsg(knobKindValue, knobGroup, UInt8(slot), Int32(value)))
        }
        if sections.page == pageSends { send() } else { sections.show(pageSends, then: send) }   // an EQ/DYN touch took it
    }

    /// The folder and its members side by side at the sendsAlign end; again (any strip) to return. Members are the
    /// tracks right after it that carry param 81 (I2); a closed folder is opened first, since its members are unnumbered.
    func folderSpill(_ folder: UInt32) {
        guard layout == nil else { return setLayout(nil) }
        guard (controls[folder]?[paramFolderOpen] ?? 0) != 0 else {
            surface.sendControl(folder, paramFolderOpen, 1, flags: controlFlagsZero)
            controls[folder, default: [:]][paramFolderOpen] = 1
            return after(folderOpenWaitS) { [unowned self] in folderSpill(folder) }
        }
        guard let track = trackFor(folder) else { return }
        var members: [UInt32] = []
        while let o = surface.trackObjects[track + members.count + 1], controls[o]?[paramFolderMember] != nil { members.append(o) }
        guard !members.isEmpty else { return Log.write(.info, "bridge", "folder spill: track \(track) has no folder members") }
        let spill = Array(([folder] + members).prefix(hw.strips.count)).map(Optional.some)
        let blanks = [UInt32?](repeating: nil, count: hw.strips.count - spill.count)
        setLayout(profile.prefs.sendsAlign == "right" ? blanks + spill : spill + blanks)
    }
}
