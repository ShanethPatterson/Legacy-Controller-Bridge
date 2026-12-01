/// Sends on faders: one track's sends a–h (EuControl's Sends page for the focused track, E10/S2) on the eight faders
/// at one end of the surface, names on their displays and the Custom Fader LEDs lit while it lasts. And folder spill:
/// the folder and its members side by side at the same end (bridge/sends.py, bridge/bridge.py folder_spill).

extension Bridge {
    func sendsStrips() -> [Strip] {
        guard sendsObj != nil else { return [] }
        return profile.prefs.sendsAlign == "right" ? Array(bankStrips.suffix(knobSlots)) : Array(bankStrips.prefix(knobSlots))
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
        customFaderLEDsLit(on)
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
        if controls[folder]?[paramTrackType] == trackTypes["vca"] { return vcaSpill(folder) }
        guard (controls[folder]?[paramFolderOpen] ?? 0) != 0 else {
            surface.sendControl(folder, paramFolderOpen, 1, flags: controlFlagsZero)
            controls[folder, default: [:]][paramFolderOpen] = 1
            spillOpenedFolder = folder
            return after(folderOpenWaitS) { [unowned self] in folderSpill(folder) }
        }
        guard let track = trackFor(folder) else { return }
        var members: [UInt32] = []
        while let o = surface.trackObjects[track + members.count + 1], let level = controls[o]?[paramFolderMember], level != Int(folderTopLevel) {
            members.append(o)
        }
        guard !members.isEmpty else { return Log.write(.info, "bridge", "folder spill: track \(track) has no folder members") }
        spill(folder, members)
    }

    /// Back from a spill to the bank; a folder the spill had to open is closed again (param 80 taps toggle).
    func endSpill() {
        if let folder = spillOpenedFolder, (controls[folder]?[paramFolderOpen] ?? 0) != 0 {
            surface.sendControl(folder, paramFolderOpen, 1, flags: controlFlagsZero)
        }
        spillOpenedFolder = nil
        setLayout(nil)
    }

    /// A VCA and the tracks it controls: EuControl's Mix page lists them by name while the VCA is focused (L1).
    func vcaSpill(_ vca: UInt32) {
        if focusObj != vca { surface.sendControl(vca, paramSelect, selectTapValue, flags: controlFlagsTap[paramSelect]!) }
        after(focusWaitS) { [unowned self] in
            sections.page = nil
            sections.show(pageMix) { [unowned self] in
                sections.readAllPages { [unowned self] pages in
                    let wanted = Set(pages.flatMap(\.values).filter { !$0.isEmpty })
                    let members = surface.trackObjects.sorted { $0.key < $1.key }.map(\.value).filter { names[$0].map(wanted.contains) == true }
                    sections.page = nil
                    sections.prime()
                    guard !members.isEmpty else { return Log.write(.info, "bridge", "VCA spill: no tracks under \(names[vca] ?? "?")") }
                    spill(vca, members)
                }
            }
        }
    }

    /// The tracks sharing this track's group (param 29: the group colour), this one first.
    func groupSpill(_ obj: UInt32) {
        guard let color = controls[obj]?[paramGroupColor], color != noGroupColor else {
            return Log.write(.info, "bridge", "group spill: \(names[obj] ?? "?") is in no group")
        }
        spill(obj, surface.trackObjects.sorted { $0.key < $1.key }.map(\.value).filter { $0 != obj && controls[$0]?[paramGroupColor] == color })
    }

    /// The master and its members side by side at the sendsAlign end.
    private func spill(_ master: UInt32, _ members: [UInt32]) {
        let spill = Array(([master] + members).prefix(bankStrips.count)).map(Optional.some)
        let blanks = [UInt32?](repeating: nil, count: bankStrips.count - spill.count)
        (activeLayout, layoutPage) = (nil, 0)
        setLayout(profile.prefs.sendsAlign == "right" ? blanks + spill : spill + blanks)
    }
}

/// Custom fader layouts (Profile.layouts): tracks by name, blanks anywhere; Bank pages through a long one.
extension Bridge {
    /// Layout n's tracks as objects: each name finds the first track (by number) with that name; missing = blank.
    func resolveLayout(_ n: Int) -> [UInt32?]? {
        guard profile.layouts.indices.contains(n - 1) else { return nil }
        if let rule = profile.layouts[n - 1].rule {
            return surface.trackObjects.sorted { $0.key < $1.key }.map(\.value).filter { controls[$0]?[rule.param] == rule.value }
        }
        let byName = Dictionary(surface.trackObjects.sorted { $0.key < $1.key }.compactMap { _, obj in names[obj].map { ($0, obj) } },
                                uniquingKeysWith: { first, _ in first })
        return profile.layouts[n - 1].tracks.map { $0.flatMap { byName[$0] } }
    }

    /// Show layout n (nil = back to plain banking, also ending a folder spill).
    func recallLayout(_ n: Int?) {
        let resolved = n.flatMap(resolveLayout)
        (activeLayout, layoutPage) = (resolved == nil ? nil : n, 0)
        setLayout(resolved)
        Log.write(.info, "bridge", activeLayout.map { "layout \($0): \(profile.layouts[$0 - 1].name)" } ?? "layout off")
    }

    /// What the strips show now becomes layout n (created if needed).
    func storeLayout(_ n: Int) {
        let shown = bankStrips.map { objectFor($0).flatMap { names[$0] } }
        var layouts = profile.layouts
        while layouts.count < n { layouts.append(FaderLayout(name: "Layout \(layouts.count + 1)", tracks: [])) }
        var tracks = layouts[n - 1].tracks, start = activeLayout == n ? layoutPage * bankStrips.count : 0
        if start + shown.count > tracks.count { tracks += Array(repeating: nil, count: start + shown.count - tracks.count) }
        tracks.replaceSubrange(start..<start + shown.count, with: shown)   // this page only; the others stay
        layouts[n - 1].tracks = tracks
        profile.layouts = layouts
        Log.write(.info, "bridge", "stored layout \(n): \(shown.compactMap { $0 }.count) tracks")
        onProfileChange(profile)
    }
}
