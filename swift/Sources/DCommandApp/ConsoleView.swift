import DCommandKit
import SwiftUI

/// The console skeleton: every unit left to right as connected, with the strip template (programmed once for every
/// strip) and the main unit's sections. Hover shows a control's action; click selects it for the inspector.
struct ConsoleView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(alignment: .top, spacing: 0) {
            ScrollView([.vertical, .horizontal]) { ConsoleCanvas() }
            if !model.simulating { InspectorView().frame(width: 320) }
        }
        .toolbar { Toggle("Simulate", systemImage: "hand.tap", isOn: $model.simulating).help("Play the console on screen") }
    }
}

/// The units and the programmable sections (also rendered by `--snapshot`).
struct ConsoleCanvas: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(model.profile.prefs.units, id: \.self) { UnitView(unit: $0) }
            }
            HStack(alignment: .top, spacing: 16) {
                TemplateView(title: "Strip · top", rows: StripLayout.top)
                TemplateView(title: "Strip · bottom", rows: StripLayout.bottom)
                if model.profile.prefs.units.contains(where: mainUnitModels.contains) { MainSectionsView() }
            }
            if model.profile.prefs.units.contains(where: mainUnitModels.contains) {
                HStack(alignment: .top, spacing: 16) {
                    PluginSectionView(title: "DYNAMICS", display: "DYNAM", columns: PluginLayout.dynamics, edit: PluginLayout.edit(dynSection))
                    PluginSectionView(title: "EQ", display: "EQ", columns: PluginLayout.eq, edit: PluginLayout.edit(eqSection))
                }
            }
        }
        .padding(20)
    }
}

/// A unit, one column per strip, showing what the bridge drives on the hardware (the same state, mirrored): it doubles
/// as a simulator, since its switches and faders feed the bridge exactly as the console's do.
private struct UnitView: View {
    let unit: String
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<(unitStrips[unit] ?? 0), id: \.self) { StripMirror(unit: unit, index: $0) }
            if mainUnitModels.contains(unit) {
                VStack(spacing: 4) {                                  // Dynamics | Monitor, EQ | Soft keys, Transport (p.7)
                    HStack(spacing: 4) { section(knobs: 3); section(knobs: 2) }
                    HStack(spacing: 4) { section(knobs: 4); section(knobs: 0, keys: 8) }
                    section(knobs: 0, keys: 6, width: 164)
                }
                .padding(.leading, 6)
            }
        }
        .padding(8)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 8))
        .help(mainUnitModels.contains(unit) ? "Main unit" : "Fader module")
    }

    private func section(knobs: Int, keys: Int = 0, width: CGFloat = 80) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<knobs, id: \.self) { _ in Circle().fill(Theme.blue).frame(width: 10, height: 10) }
            ForEach(0..<keys, id: \.self) { _ in Capsule().fill(Theme.green).frame(width: 7, height: 5) }
        }
        .frame(width: width, height: 38)
        .background(Theme.inset, in: RoundedRectangle(cornerRadius: 3))
    }
}

private struct StripMirror: View {
    @Environment(AppModel.self) private var model
    let unit: String, index: Int
    @State private var dragging = false
    private static let faderHeight: CGFloat = 90, capColors = [(switchSelect, Theme.green), (switchSolo, Theme.yellow), (switchMute, Theme.red)]

    var body: some View {
        let state = model.console[unit] ?? UnitSnapshot()
        let a = UInt8(index)
        VStack(spacing: 4) {
            Circle().fill(Theme.blue).frame(width: 14, height: 14)
                .overlay(Circle().trim(from: 0, to: ring(state)).stroke(Theme.lcdText, lineWidth: 2).rotationEffect(.degrees(135)).padding(-2))
            Text(state.texts[Address(a, nameCell)] ?? "").font(.system(size: 7, design: .monospaced)).foregroundStyle(Theme.lcdText)
                .frame(width: 34, height: 10).background(Theme.lcd, in: RoundedRectangle(cornerRadius: 1))
            ForEach(Self.capColors, id: \.0) { b, color in
                Capsule().fill(color.opacity(state.leds[Address(a, b)] == 1 ? 1 : 0.3)).frame(width: 18, height: 7)
                    .onTapGesture { press(b) }
            }
            HStack(alignment: .bottom, spacing: 2) {
                meter(state.meters[index]?[0] ?? 0)
                fader(state.faders[index] ?? 0)
                meter(state.meters[index]?[2] ?? 0)
            }
        }
        .padding(.vertical, 6)
        .frame(width: 38)
    }

    private func ring(_ state: UnitSnapshot) -> CGFloat {      // ring bit 31 (CCW) … 17 (CW) as a 270° arc
        guard let bit = state.rings[Address(UInt8(index), stripKnobUpper)] ?? state.rings[Address(UInt8(index), stripKnobLower)] else { return 0 }
        return CGFloat(ringCCWBit - bit + 1) / CGFloat(ringLEDs) * 0.75
    }

    private func meter(_ word: UInt32) -> some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(Color(white: 0.15))
            Rectangle().fill(Theme.green).frame(height: Self.faderHeight * CGFloat(word.nonzeroBitCount) / 32)
        }
        .frame(width: 3, height: Self.faderHeight)
    }

    private func fader(_ position: Int) -> some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.2)).frame(width: 4)
            RoundedRectangle(cornerRadius: 2).fill(LinearGradient(colors: [.white, Color(white: 0.6)], startPoint: .top, endPoint: .bottom))
                .frame(width: 16, height: 9).offset(y: -CGFloat(position) / CGFloat(faderMaxPosition) * (Self.faderHeight - 9))
        }
        .frame(width: 18, height: Self.faderHeight)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            if !dragging { dragging = true; touch(true) }
            let fraction = 1 - max(0, min(1, drag.location.y / Self.faderHeight))
            model.simulate(.fader(unit: unit, strip: index, position: Int(fraction * CGFloat(faderMaxPosition))))
        }.onEnded { _ in dragging = false; touch(false) })
    }

    private func press(_ b: UInt8) {
        model.simulate(.switch(unit: unit, a: UInt8(index), b: b, pressed: true))
        model.simulate(.switch(unit: unit, a: UInt8(index), b: b, pressed: false))
    }

    private func touch(_ on: Bool) { model.simulate(.switch(unit: unit, a: UInt8(index), b: faderTouchB, pressed: on)) }
}

private struct TemplateView: View {
    let title: String, rows: [[ControlSpec]]
    var body: some View {
        VStack(spacing: 8) {
            Text(title.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(Theme.ink)
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 10) { ForEach(rows[i]) { ControlView(control: $0) } }
            }
        }
        .padding(14)
        .frame(width: 150)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct MainSectionsView: View {
    enum Section { case softKeys, session, transport }
    var sections: [Section] = [.softKeys, .session, .transport]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if sections.contains(.softKeys) {
                PanelSection(title: "SOFT KEYS") {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(76)), count: 6), spacing: 8) {
                        ForEach(MainLayout.softKeys) { ControlView(control: $0, display: true) }
                        ForEach(MainLayout.softKeyGroups, id: \.0) { _, keys in ForEach(keys) { ControlView(control: $0) } }
                    }
                }
            }
            if sections.contains(.session) {
                PanelSection(title: "SESSION") { HStack(spacing: 16) { ForEach(MainLayout.session) { ControlView(control: $0) } } }
            }
            if sections.contains(.transport) {
                PanelSection(title: "TRANSPORT") { HStack(spacing: 16) { ForEach(MainLayout.transport) { ControlView(control: $0, big: true) } } }
            }
        }
    }
}

/// An EQ or Dynamics section: knob columns, then the display and the shared switch block.
private struct PluginSectionView: View {
    let title: String, display: String, columns: [PluginLayout.Column], edit: [[ControlSpec]]
    var body: some View {
        PanelSection(title: title) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(columns.indices, id: \.self) { i in
                    VStack(spacing: 10) {
                        if !columns[i].title.isEmpty { Text(columns[i].title).font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.ink).fixedSize() }
                        ForEach(columns[i].controls) { ControlView(control: $0) }
                    }
                    .padding(8)
                    .background(Theme.inset.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                }
                VStack(alignment: .leading, spacing: 8) {
                    ControlView(control: ControlSpec(display, .clear, .display))
                    ForEach(edit.indices, id: \.self) { r in HStack(spacing: 8) { ForEach(edit[r]) { ControlView(control: $0) } } }
                }
            }
        }
    }
}

private struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption2.weight(.bold)).foregroundStyle(Theme.ink)
            content
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// One control, drawn like the hardware. Programmable ones select on click and show their action on hover.
struct ControlView: View {
    @Environment(AppModel.self) private var model
    let control: ControlSpec
    var display = false, big = false

    var body: some View {
        let selected = model.selection == control
        VStack(spacing: 3) {
            if display { lcd(liveText ?? control.label).frame(width: 70) }
            shape
                .shadow(color: control.color, radius: lit ? 6 : 0)                  // lit on the console right now
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: selected ? 2 : 0).padding(-3))
            if !display && (control.kind == .cap || control.kind == .knob) {
                Text(control.label).font(.system(size: 9)).foregroundStyle(Theme.ink).fixedSize()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { tap() }
        .help(control.target == .none ? control.label : summary(model.binding(for: control)))
    }

    /// Edit: select for the inspector. Simulate: press it on the console (strip templates have no single strip).
    private func tap() {
        guard model.simulating else { if control.target != .none { model.selection = control }; return }
        guard let a = mainAddress, let unit = model.profile.prefs.units.first(where: mainUnitModels.contains) else { return }
        for pressed in [true, false] { model.simulate(.switch(unit: unit, a: a.a, b: a.b, pressed: pressed)) }
    }

    private var mainAddress: Address? { if case .main(let a) = control.target { a } else { nil } }
    private var mainState: UnitSnapshot? { model.profile.prefs.units.first(where: mainUnitModels.contains).flatMap { model.console[$0] } }
    private var lit: Bool { mainAddress.flatMap { mainState?.leds[$0] } == 1 }

    /// A soft key's display text on the console (bottom row over the Func keys), if any.
    private var liveText: String? {
        guard let a = mainAddress, let i = consoleFuncKeys.firstIndex(of: a.b), a.a == softkeyPanel,
              let text = mainState?.texts[softkeyDisplayBottom[i]], !text.isEmpty else { return nil }
        return text
    }

    @ViewBuilder private var shape: some View {
        switch control.kind {
        case .cap:
            Capsule().fill(control.color).frame(width: big ? 44 : control.wide ? 60 : 34, height: big ? 26 : 18)
        case .knob:
            Circle().fill(RadialGradient(colors: [Theme.blue.opacity(0.9), Color(red: 0.1, green: 0.2, blue: 0.34)],
                                         center: .topLeading, startRadius: 2, endRadius: 30))
                .overlay(Circle().stroke(Color(white: 0.62), lineWidth: 3)).frame(width: 42, height: 42)
        case .display:
            lcd(control.label).frame(width: 100)
        case .fader:
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.18)).frame(width: 6, height: 150)
                RoundedRectangle(cornerRadius: 2).fill(LinearGradient(colors: [.white, Color(white: 0.6)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 30, height: 18).offset(y: 40)
            }
        }
    }

    private func lcd(_ text: String) -> some View {
        Text(text).font(.system(size: 10, design: .monospaced)).foregroundStyle(Theme.lcdText)
            .frame(maxWidth: .infinity).padding(.vertical, 3).background(Theme.lcd, in: RoundedRectangle(cornerRadius: 2))
    }
}
