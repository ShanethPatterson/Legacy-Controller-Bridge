import DCommandKit
import SwiftUI

/// One physical control as the app draws it: its printed label, cap colour, shape, and what it is bound to.
struct ControlSpec: Identifiable, Hashable {
    enum Kind { case cap, knob, display, fader }
    enum Target: Hashable { case main(Address), strip(UInt8), none }
    let label: String, color: Color, kind: Kind, target: Target, wide: Bool
    var id: String { "\(target)-\(label)" }
    init(_ label: String, _ color: Color = Theme.green, _ kind: Kind = .cap, target: Target = .none, wide: Bool = false) {
        (self.label, self.color, self.kind, self.target, self.wide) = (label, color, kind, target, wide)
    }
}

/// Cap colours and panel greys from the manual's panel drawings (D-Command Guide pp. 7, 85).
enum Theme {
    static let green = Color(red: 0.31, green: 0.75, blue: 0.42), red = Color(red: 0.79, green: 0.34, blue: 0.29)
    static let yellow = Color(red: 0.89, green: 0.76, blue: 0.24), blue = Color(red: 0.24, green: 0.38, blue: 0.72)
    static let panel = LinearGradient(colors: [Color(white: 0.82), Color(white: 0.73)], startPoint: .top, endPoint: .bottom)
    static let inset = Color(white: 0.88), ink = Color(white: 0.17)
    static let background = LinearGradient(colors: [Color(white: 0.17), Color(white: 0.11), Color(white: 0.06)],
                                           startPoint: .top, endPoint: .bottom)
    static let lcd = Color(red: 0.08, green: 0.1, blue: 0.08), lcdText = Color(red: 0.49, green: 0.88, blue: 0.56)
}

/// Strip template rows, top to bottom, with the console's switch bytes (docs/dcommand-switch-map.md).
enum StripLayout {
    static let top: [[ControlSpec]] = [
        [ControlSpec("Encoder 1", Theme.blue, .knob)], [ControlSpec("SEND A", .clear, .display)],
        [ControlSpec("Sel", target: .strip(0x12)), ControlSpec("B·M·P", target: .strip(0x18))],
        [ControlSpec("Encoder 2", Theme.blue, .knob)], [ControlSpec("<C>", .clear, .display)],
        [ControlSpec("Sel", target: .strip(0x13)), ControlSpec("B·M·P", target: .strip(0x19))],
        [ControlSpec("Pg Dn", target: .strip(0x21)), ControlSpec("Pg Up", target: .strip(0x20))],
        [ControlSpec("Inserts", target: .strip(0x26)), ControlSpec("Pan", target: .strip(0x23))],
        [ControlSpec("Byp·Spil", target: .strip(0x27)), ControlSpec("Sends", target: .strip(switchSends))],
    ]
    static let bottom: [[ControlSpec]] = [
        [ControlSpec("Input", target: .strip(switchInputMonitor)), ControlSpec("Rec", Theme.red, target: .strip(switchRecEnable))],
        [ControlSpec("Select", target: .strip(switchSelect), wide: true)],
        [ControlSpec("Solo", Theme.yellow, target: .strip(switchSolo), wide: true)],
        [ControlSpec("Mute", Theme.red, target: .strip(switchMute), wide: true)],
        [ControlSpec("KICK", .clear, .display)],
        [ControlSpec("Auto", Theme.blue, target: .strip(switchAutoMode)), ControlSpec("Trim", Theme.yellow, target: .strip(switchAutoTrim))],
        [ControlSpec("Fader", .clear, .fader)],
    ]
}

/// Main-unit sections drawn so far, laid out as on the panel (manual pp. 7, 84, 85).
enum MainLayout {
    static func key(_ label: String, _ a: UInt8, _ b: UInt8, _ color: Color = Theme.green) -> ControlSpec {
        ControlSpec(label, color, .cap, target: .main(Address(a, b)))
    }
    static let softKeys = (0..<6).map { key("Soft \($0 + 1)", softkeyPanel, consoleFuncKeys[$0]) }
    static let softKeyGroups: [(String, [ControlSpec])] = [
        ("MANAGEMENT", [key("Snapshot", softkeyPanel, 0x00), key("Group", softkeyPanel, 0x01), key("Track", softkeyPanel, 0x02), key("Playlist", softkeyPanel, 0x03),
                        key("Window", softkeyPanel, 0x04), key("Audio Files", softkeyPanel, 0x14)]),
        ("EDIT", [key("Func 1", softkeyPanel, 0x05), key("Func 2", softkeyPanel, 0x06), key("Func 3", softkeyPanel, 0x07), key("Modes", softkeyPanel, 0x08),
                  key("Tools", softkeyPanel, 0x09), key("Show/Hide", softkeyPanel, 0x15)]),
        ("MEM/MIDI · PREFS · TRK SIZE", [key("Mem Loc", softkeyPanel, 0x0A), key("MIDI", softkeyPanel, 0x0C), key("User", softkeyPanel, 0x0E),
                                         key("Operation", softkeyPanel, 0x10), key("Meter", softkeyPanel, 0x12), key("Up", softkeyPanel, 0x16)]),
        ("AUTOMATION", [key("Auto Match", softkeyPanel, 0x0B), key("Join", softkeyPanel, 0x0D), key("Actions", softkeyPanel, 0x0F), key("Modes", softkeyPanel, 0x11),
                        key("Utility", softkeyPanel, 0x13), key("Down", softkeyPanel, 0x17)]),
    ]
    static let session = [key("Go To", sessionPanel, 0x02, Theme.yellow), key("Clear Clip", sessionPanel, 0x01, Theme.red),
                          key("All Notes Off", sessionPanel, 0x03), key("Publish", sessionPanel, 0x04, Theme.red), key("Save", sessionPanel, 0x05, Theme.red),
                          key("Redo", sessionPanel, 0x06), key("Undo", sessionPanel, 0x07)]
    static let transport = [key("Rew", transportPanel, 0x03, Theme.yellow), key("FF", transportPanel, 0x04, Theme.yellow),
                            key("Stop", transportPanel, 0x05, Theme.yellow), key("Play", transportPanel, 0x06), key("Record", transportPanel, 0x07, Theme.red),
                            key("Loop", transportPanel, 0x1D)]
}

/// The EQ and Dynamics sections as on the panel (manual pp. 61–73, docs/dcommand-switch-map.md). Knobs and the switches
/// the bridge drives itself (band In, Shape, Cycle, Bypass, Page) are fixed; the rest are programmable main-unit switches.
enum PluginLayout {
    typealias Column = (title: String, controls: [ControlSpec])
    private static func knob(_ label: String) -> ControlSpec { ControlSpec(label, Theme.blue, .knob) }
    private static let shape = ControlSpec("Shape", Theme.blue), bandIn = ControlSpec("In", Theme.yellow)
    private static let noShape = ControlSpec(" ", .clear)          // keeps the knob rows level across the bands

    static let eq: [Column] = [
        ("LF/HPF", [knob("Q"), shape, knob("Freq"), knob("Gain"), bandIn]),
        ("LMF/MF", [knob("Q"), noShape, knob("Freq"), knob("Gain"), bandIn]),
        ("HMF/LVL", [knob("Q / In"), noShape, knob("Freq / Out"), knob("Gain"), bandIn]),
        ("HF/LPF", [knob("Q"), shape, knob("Freq"), knob("Gain"), bandIn]),
    ]
    static let dynamics: [Column] = [("", [knob("Knee"), knob("Ratio")]), ("", [knob("Attack"), knob("Release")]),
                                     ("", [knob("Gain"), knob("Thresh")])]

    /// Channel Select and the edit/display switches, shared by both sections (Dynamics adds the key switches).
    static func edit(_ a: UInt8) -> [[ControlSpec]] {
        func key(_ label: String, _ b: UInt8, _ color: Color = Theme.green) -> ControlSpec { MainLayout.key(label, a, b, color) }
        let keys = a == dynSection ? [key("Ext Key", 0x39), key("Key Lstn", 0x3A)] : []
        return [[key("Lock", 0x04), key("Save", 0x08), key("L", 0x07), key("C", 0x09), key("R", 0x0B)],
                [key("Save As", 0x03), key("Ls", 0x0C), key("LFE", 0x0D), key("Rs", 0x0E)],
                [key("Link", 0x06), key("Sel·Link·Byp", 0x14, Theme.blue)],
                keys + [key("Auto", 0x12), key("Safe", 0x13)],
                [key("Compare", 0x11), key("Window", 0x10)],
                [ControlSpec("Cycle", Theme.blue), ControlSpec("Bypass", Theme.yellow), ControlSpec("Page", Theme.yellow)]]
    }
}

/// Human titles for actions (the profile stores the bridge's action names).
func title(_ action: Action?) -> String {
    guard let action else { return "Nothing" }
    switch action {
    case .softkeyLabel(let label): return "Soft key · \(label)"
    case .softkey(let key): return String(format: "Soft key %02x.%02x", key.bank, key.key)
    case .layout(let n): return "Layout \(n)"
    case .layoutStore(let n): return "Store layout \(n)"
    case .softkeyPage(let n): return "Soft key page \(n)"
    case .layoutMenu: return "Layouts on the soft keys"
    default:
        return action.name.split(separator: ".").last.map { $0.replacingOccurrences(of: "_", with: " ").capitalized } ?? action.name
    }
}

func summary(_ binding: SwitchBinding?) -> String {
    guard let binding else { return "Nothing" }
    return PressGesture.allCases.compactMap { g in binding.actions[g].map { (g == .press ? "" : "\(g.rawValue.capitalized): ") + title($0) } }
        .joined(separator: " · ")
}
