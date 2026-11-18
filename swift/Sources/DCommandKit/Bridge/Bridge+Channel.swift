/// Channel mode: one of EuControl's knob pages for the focused track (Inserts, Sends, Pan, …) on the upper encoders of
/// the main unit's eight strips, each display naming its knob, the value while touched (S1 Channel mode [S1 40]; the
/// D-Command's own per-strip Sends/Inserts need per-strip knob sets, capture N0). EQ/DYN touches borrow the page and
/// the next channel knob takes it back, as sends on faders do.

extension Bridge {
    /// The main unit's strips, else the surface's last eight.
    func channelStrips() -> [Strip] {
        guard channelPage != nil else { return [] }
        let main = hw.strips.filter { $0.unit == hw.main }
        return Array((main.isEmpty ? Array(bankStrips.suffix(knobSlots)) : main).prefix(knobSlots))
    }

    func channelSlot(_ strip: Strip, _ row: UInt8) -> Int? { row == stripKnobUpper ? channelStrips().firstIndex(of: strip) : nil }

    /// The page on the encoders, or the same page again: back to pan.
    func toggleChannel(_ page: UInt8) {
        channelPage = channelPage == page ? nil : page
        sections.page = nil
        if let page = channelPage { sections.show(page) { [unowned self] in paintAll() } } else { sections.prime(); paintAll() }
    }

    private func onChannelPage(_ work: @escaping () -> Void) {
        guard let page = channelPage else { return }
        sections.page == page ? work() : sections.show(page, then: work)
    }

    func channelTouch(_ slot: Int, _ pressed: Bool) {
        if pressed { channelTouched.insert(slot) } else { channelTouched.remove(slot) }
        onChannelPage { [unowned self] in surface.sendRaw(knobMsg(knobKindTouch, knobGroup, UInt8(slot), pressed ? 1 : 0)) }
        if !pressed { after(readoutHoldS) { [unowned self] in channelUpdated(slot) } } else { channelUpdated(slot) }
    }

    func channelTurn(_ slot: Int, _ delta: Int) {
        onChannelPage { [unowned self] in
            let target = knobTarget(sections.positions[slot] ?? knobMax / 2, delta)
            sections.positions[slot] = target
            surface.sendRaw(knobMsg(knobKindValue, knobGroup, UInt8(slot), Int32(target)))
            channelUpdated(slot)
        }
    }

    /// The upper encoder's Sel pushes the knob (opens an insert, steps into a send), B/M/P taps In (bypass, mute).
    func channelSwitch(_ slot: Int, _ b: UInt8) {
        onChannelPage { [unowned self] in sections.tap(b == encoderSelUpper ? knobKindPush : knobKindIn, knobGroup, UInt8(slot)) }
    }

    func channelBack() { onChannelPage { [unowned self] in sections.tap(knobKindBack, knobGroup, 0) } }

    /// EuControl's config browser on the channel knobs: Sel steps in (slot -> category -> plug-in, or a send's
    /// destination list), B/M/P (In) commits (I1, S2). HYPOTHESIS on the console: config on/off is one tap each.
    func channelConfig() { onChannelPage { [unowned self] in sections.tap(knobKindConfig, knobGroup, 0) } }

    /// Repaint one channel knob while its page is the one shown (another page's labels are not this knob's).
    func channelUpdated(_ slot: Int) {
        let strips = channelStrips()
        guard slot < strips.count, sections.page == channelPage else { return }
        paintChannel(strips[slot], slot)
    }

    func paintChannel(_ strip: Strip, _ slot: Int) {
        let text = channelTouched.contains(slot) ? fitValue(sections.values[slot] ?? "") : abbreviate(sections.names[slot] ?? "")
        let bit = sections.positions[slot].map(ringBit)
        command(strip.unit) { st in
            st.setText(UInt8(strip.index), stripKnobCell[stripKnobUpper]!, text)
            st.setRing(UInt8(strip.index), stripKnobUpper, bit)
        }
    }
}
