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
    static let softKeys = (0..<6).map { key("Soft \($0 + 1)", 0x1F, consoleFuncKeys[$0]) }
    static let softKeyGroups: [(String, [ControlSpec])] = [
        ("MANAGEMENT", [key("Snapshot", 0x1F, 0x00), key("Group", 0x1F, 0x01), key("Track", 0x1F, 0x02), key("Playlist", 0x1F, 0x03),
                        key("Window", 0x1F, 0x04), key("Audio Files", 0x1F, 0x14)]),
        ("EDIT", [key("Func 1", 0x1F, 0x05), key("Func 2", 0x1F, 0x06), key("Func 3", 0x1F, 0x07), key("Modes", 0x1F, 0x08),
                  key("Tools", 0x1F, 0x09), key("Show/Hide", 0x1F, 0x15)]),
        ("MEM/MIDI · PREFS · TRK SIZE", [key("Mem Loc", 0x1F, 0x0A), key("MIDI", 0x1F, 0x0C), key("User", 0x1F, 0x0E),
                                         key("Operation", 0x1F, 0x10), key("Meter", 0x1F, 0x12), key("Up", 0x1F, 0x16)]),
        ("AUTOMATION", [key("Auto Match", 0x1F, 0x0B), key("Join", 0x1F, 0x0D), key("Actions", 0x1F, 0x0F), key("Modes", 0x1F, 0x11),
                        key("Utility", 0x1F, 0x13), key("Down", 0x1F, 0x17)]),
    ]
    static let session = [key("Go To", 0x1E, 0x02, Theme.yellow), key("Clear Clip", 0x1E, 0x01, Theme.red),
                          key("All Notes Off", 0x1E, 0x03), key("Publish", 0x1E, 0x04, Theme.red), key("Save", 0x1E, 0x05, Theme.red),
                          key("Redo", 0x1E, 0x06), key("Undo", 0x1E, 0x07)]
    static let transport = [key("Rew", 0x18, 0x03, Theme.yellow), key("FF", 0x18, 0x04, Theme.yellow),
                            key("Stop", 0x18, 0x05, Theme.yellow), key("Play", 0x18, 0x06), key("Record", 0x18, 0x07, Theme.red),
                            key("Loop", 0x18, 0x1D)]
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
    default:
        return action.name.split(separator: ".").last.map { $0.replacingOccurrences(of: "_", with: " ").capitalized } ?? action.name
    }
}

func summary(_ binding: SwitchBinding?) -> String {
    guard let binding else { return "Nothing" }
    return PressGesture.allCases.compactMap { g in binding.actions[g].map { (g == .press ? "" : "\(g.rawValue.capitalized): ") + title($0) } }
        .joined(separator: " · ")
}
