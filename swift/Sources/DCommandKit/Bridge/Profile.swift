import Foundation

/// The profile: switch -> action mapping and preferences, the user-assignable layer (edited by the app).
/// JSON (same file as the Python bridge): {"main_unit": {"18/06": "transport.play"}, "strip": {"45": "track.mute"},
/// "prefs": {...}}. Main-unit switches are "a/b" hex; strip switches are the switch byte in hex, the same on every strip.
/// Entries override the defaults; "none" unassigns. A value may be {"press", "double", "hold", "instant"}.

public enum TrackAction: String, CaseIterable, Sendable {
    case mute, solo, select, rec, input, automation, trim
    case sendsOnFaders = "sends_on_faders", folderSpill = "folder_spill", folderOpen = "folder_open", groupSpill = "group_spill"
}

public enum Action: Hashable, Sendable {
    case transport(UInt8), transportHold(UInt8), automation(Int), automationTrim, soloClear, layoutMenu
    case held(String), bank(Int), nudge(Int), track(TrackAction)
    case softkey(SoftKey), softkeyLabel(String)
    case layout(Int), layoutStore(Int)                // custom fader layout N (1-based): recall/toggle, store
    case channel(UInt8)                               // Channel mode: EuControl knob page on the main unit's encoders
    case channelBack                                  // Channel mode: out of an open plug-in (8d 03)
    case channelConfig                                // Channel mode: config (assign inserts / sends; In commits)
    case softkeyPage(Int)                             // show EuControl soft-key grid page N (1-based); HYPOTHESIS (S2)

    static let named: [String: Action] = {
        var out: [String: Action] = ["transport.play": .transport(transportPlay), "transport.stop": .transport(transportStop),
            "transport.loop": .transport(transportLoop), "transport.record": .transport(transportRecord),
            "transport.rtz": .transport(transportGoToStart), "transport.rewind": .transportHold(transportRewind),
            "transport.ff": .transportHold(transportFF), "automation.write": .automation(autoWrite),
            "automation.touch": .automation(autoTouch), "automation.read": .automation(autoRead),
            "automation.latch": .automation(autoLatch), "automation.off": .automation(autoOff),
            "automation.trim": .automationTrim, "solo_clear": .soloClear, "bank.left": .bank(-1), "bank.right": .bank(1),
            "nudge.left": .nudge(-1), "nudge.right": .nudge(1), "layout.menu": .layoutMenu]
        for (name, page) in channelPages { out["channel." + name] = .channel(page) }
        out["channel.back"] = .channelBack
        out["channel.config"] = .channelConfig
        for name in heldActions { out[name] = .held(name) }
        for t in TrackAction.allCases { out["track." + t.rawValue] = .track(t) }
        return out
    }()
    public static let names = named.keys.sorted()
    static let heldActions = ["do_to_all", "do_to_selected", "set_to_default", "modifier.shift", "modifier.ctrl", "modifier.option", "modifier.cmd"]

    /// "transport.play", "softkey:Save" (the EuControl soft key with that label) or "softkey.02.01" (bank.key, hex).
    public init?(_ name: String) {
        func number(after prefix: String) -> Int? {
            name.hasPrefix(prefix) ? Int(name.dropFirst(prefix.count)).flatMap { $0 > 0 ? $0 : nil } : nil
        }
        if let action = Self.named[name] {
            self = action
        } else if let n = number(after: "softkey.page.") {
            self = .softkeyPage(n)
        } else if let n = number(after: "layout.store.") {
            self = .layoutStore(n)
        } else if let n = number(after: "layout.") {
            self = .layout(n)
        } else if name.hasPrefix("softkey:"), name.count > 8 {
            self = .softkeyLabel(String(name.dropFirst(8)))
        } else if name.hasPrefix("softkey."), case let parts = name.dropFirst(8).split(separator: "."), parts.count == 2,
                  let bank = UInt8(parts[0], radix: 16), let key = UInt8(parts[1], radix: 16) {
            self = .softkey(SoftKey(bank, key))
        } else {
            return nil
        }
    }

    public var name: String {
        switch self {
        case .softkey(let k): String(format: "softkey.%02x.%02x", k.bank, k.key)
        case .softkeyLabel(let label): "softkey:" + label
        case .layout(let n): "layout.\(n)"
        case .softkeyPage(let n): "softkey.page.\(n)"
        case .layoutStore(let n): "layout.store.\(n)"
        default: Self.named.first { $0.value == self }!.key
        }
    }
}

public struct FaderLayout: Equatable, Sendable {
    public var name: String
    public var tracks: [String?]
    /// "color:<argb>" or "type:<audio|aux|vca|…>": every such track in session order instead of `tracks`.
    public var match: String?
    public init(name: String, tracks: [String?], match: String? = nil) { (self.name, self.tracks, self.match) = (name, tracks, match) }

    /// (param, value) a matching layout selects tracks by.
    public var rule: (param: UInt32, value: Int)? {
        guard let match, case let parts = match.split(separator: ":", maxSplits: 1), parts.count == 2 else { return nil }
        if parts[0] == "color", let argb = Int(parts[1]) { return (paramTrackColor, argb) }
        if parts[0] == "type", let type = trackTypes[String(parts[1])] { return (paramTrackType, type) }
        return nil
    }
}

public enum PressGesture: String, CaseIterable, Sendable { case press, double, hold }

/// What one switch does: an action per gesture, and whether a double still fires the single at once.
public struct SwitchBinding: Equatable, Sendable {
    public var actions: [PressGesture: Action]
    public var instant = false
    public init(_ actions: [PressGesture: Action], instant: Bool = false) { (self.actions, self.instant) = (actions, instant) }
    var usesGestures: Bool { actions[.double] != nil || actions[.hold] != nil }
}

public struct Profile: Sendable {
    public var main: [Address: SwitchBinding]
    public var strip: [UInt8: SwitchBinding]
    public var prefs: Prefs
    /// Custom fader layouts: tracks by name, nil = a blank fader; longer than the surface = pages.
    public var layouts: [FaderLayout] = []
    /// Plug-in name -> which parameter each EQ / DYN knob drives, for plug-ins EuControl leaves unmapped (PluginMaps.swift).
    public var pluginMaps: [String: [KnobRole: String]] = [:]

    public init(main: [Address: SwitchBinding] = Profile.defaultMain, strip: [UInt8: SwitchBinding] = Profile.defaultStrip,
                prefs: Prefs = Prefs()) {
        (self.main, self.strip, self.prefs) = (main, strip, prefs)
    }

    public static let defaultMain: [Address: SwitchBinding] = {
        var out: [Address: SwitchBinding] = [:]
        func set(_ a: Address, _ action: Action) { out[a] = SwitchBinding([.press: action]) }
        for (a, button) in consoleTransport { set(a, .transport(button)) }
        for (a, button) in consoleTransportHold { set(a, .transportHold(button)) }
        for (a, mode) in globalAutoModes { set(a, .automation(mode)) }
        for k in 0..<consoleSoftkeys { set(Address(softkeyPanel, UInt8(k)), .softkey(SoftKey(softkeyBankCommands, UInt8(k)))) }
        for (n, a) in consoleFuncKeys.enumerated() { set(Address(softkeyPanel, a), .softkey(SoftKey(softkeyBankMemLoc, UInt8(n)))) }
        set(globalAutoTrim, .automationTrim)
        set(soloClear, .soloClear)
        set(escape, .softkeyLabel("Cancel"))                // EuControl's dialog keys, LEDs follow their lights
        set(sessionSave, .softkeyLabel("Save"))
        for (a, name) in [(doToAll, "do_to_all"), (doToSelected, "do_to_selected"), (setToDefault, "set_to_default"), (modShift, "modifier.shift"),
                          (modCtrl, "modifier.ctrl"), (modOption, "modifier.option"), (modCmd, "modifier.cmd")] {
            set(a, .held(name))
        }
        for (a, step) in [(bankLeft, -1), (bankRight, 1)] { set(a, .bank(step)) }
        for (a, step) in [(nudgeLeft, -1), (nudgeRight, 1)] { set(a, .nudge(step)) }
        return out
    }()

    /// Stock D-Command strip behaviour, plus instant doubles: Select x2 spills a folder, Sends x2 puts sends on faders.
    public static let defaultStrip: [UInt8: SwitchBinding] = [
        switchMute: SwitchBinding([.press: .track(.mute)]), switchSolo: SwitchBinding([.press: .track(.solo)]),
        switchSelect: SwitchBinding([.press: .track(.select), .double: .track(.folderSpill)], instant: true),
        switchRecEnable: SwitchBinding([.press: .track(.rec)]), switchInputMonitor: SwitchBinding([.press: .track(.input)]),
        switchAutoMode: SwitchBinding([.press: .track(.automation)]), switchAutoTrim: SwitchBinding([.press: .track(.trim)]),
        switchSends: SwitchBinding([.double: .track(.sendsOnFaders)], instant: true),
    ]

    /// The defaults, overridden by the file at `path`. Throws a ConfigError naming any bad entry.
    public static func load(_ path: String?) throws -> Profile {
        var profile = Profile()
        guard let path else { return profile }
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as? [String: Any] ?? [:]
        func merge<Key>(_ section: String, into table: inout [Key: SwitchBinding], key parse: (String) -> Key?) throws {
            for (name, value) in json[section] as? [String: Any] ?? [:] {
                guard let key = parse(name) else { throw ConfigError(description: "\(path): bad \(section) switch '\(name)'") }
                var binding = table[key] ?? SwitchBinding([:])
                for (gesture, entry) in value as? [String: Any] ?? ["press": value] {
                    if gesture == "instant", let flag = entry as? Bool { binding.instant = flag; continue }
                    guard let g = PressGesture(rawValue: gesture) else {
                        throw ConfigError(description: "\(path): unknown gesture '\(gesture)' for \(name); known: press, double, hold, instant")
                    }
                    guard let actionName = entry as? String else { throw ConfigError(description: "\(path): bad \(gesture) for \(name)") }
                    if actionName == "none" { binding.actions[g] = nil; continue }
                    guard let action = Action(actionName) else {
                        throw ConfigError(description: "\(path): unknown action '\(actionName)' for \(name); known: "
                                          + Action.names.joined(separator: ", ") + ", softkey:<label> or softkey.<bank>.<key> (hex)")
                    }
                    binding.actions[g] = action
                }
                table[key] = binding.actions.isEmpty ? nil : binding
            }
        }
        try merge("main_unit", into: &profile.main) { name in
            let parts = name.split(separator: "/")
            guard parts.count == 2, let a = UInt8(parts[0], radix: 16), let b = UInt8(parts[1], radix: 16) else { return nil }
            return Address(a, b)
        }
        try merge("strip", into: &profile.strip) { UInt8($0, radix: 16) }
        profile.prefs = try Prefs(json["prefs"] as? [String: Any] ?? [:], path: path)
        profile.layouts = (json["layouts"] as? [[String: Any]] ?? []).map {
            FaderLayout(name: $0["name"] as? String ?? "", tracks: ($0["tracks"] as? [Any] ?? []).map { $0 as? String },
                        match: $0["match"] as? String)
        }
        for (plugin, map) in json["plugin_maps"] as? [String: [String: String]] ?? [:] {
            profile.pluginMaps[plugin] = Dictionary(uniqueKeysWithValues: try map.map { key, parameter in
                guard let role = KnobRole(key: key) else { throw ConfigError(description: "\(path): bad plug-in map knob \(key) for \(plugin)") }
                return (role, parameter)
            })
        }
        return profile
    }
}

extension Profile {
    /// Switches whose binding differs from the defaults (the GUI's "changes from D-Command"); prefs and layouts aside.
    public var changes: Int {
        func diff<K>(_ table: [K: SwitchBinding], _ defaults: [K: SwitchBinding]) -> Int {
            Set(table.keys).union(defaults.keys).filter { table[$0] != defaults[$0] }.count
        }
        return diff(main, Self.defaultMain) + diff(strip, Self.defaultStrip)
    }

    /// The file `load` reads back: only what differs from the defaults ("none" = a default removed), plus prefs.
    public func save(to path: String) throws {
        func section<K>(_ table: [K: SwitchBinding], _ defaults: [K: SwitchBinding], _ name: (K) -> String) -> [String: Any] {
            var out: [String: Any] = [:]
            for key in Set(table.keys).union(defaults.keys) where table[key] != defaults[key] {
                guard let binding = table[key] else { out[name(key)] = "none"; continue }
                var entry: [String: Any] = Dictionary(uniqueKeysWithValues: binding.actions.map { ($0.key.rawValue, $0.value.name) })
                for g in PressGesture.allCases where entry[g.rawValue] == nil && defaults[key]?.actions[g] != nil { entry[g.rawValue] = "none" }
                if binding.instant != (defaults[key]?.instant ?? false) { entry["instant"] = binding.instant }
                out[name(key)] = entry.count == 1 && entry["press"] != nil ? entry["press"]! : entry
            }
            return out
        }
        let json: [String: Any] = [
            "main_unit": section(main, Self.defaultMain) { String(format: "%02x/%02x", $0.a, $0.b) },
            "strip": section(strip, Self.defaultStrip) { String(format: "%02x", $0) },
            "layouts": layouts.map { layout in
                ["name": layout.name, "tracks": layout.tracks.map { $0 as Any? ?? NSNull() }].merging(layout.match.map { ["match": $0] } ?? [:]) { a, _ in a }
            },
            "plugin_maps": pluginMaps.mapValues { map in Dictionary(uniqueKeysWithValues: map.map { ($0.key.key, $0.value) }) },
            "prefs": ["bank_align": prefs.bankAlign, "sends_align": prefs.sendsAlign, "meter_mono": prefs.meterMono,
                      "meter_stereo": prefs.meterStereo, "meter_range": prefs.meterRange, "units": prefs.units,
                      "follow_focus": prefs.followFocus, "focus_strip": prefs.focusStrip],
        ]
        try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: path))
    }
}

public struct Prefs: Equatable, Sendable {
    public var bankAlign = "left"       // right: a session smaller than the surface ends on the last strip
    public var sendsAlign = "right"     // which end of the surface shows sends on faders and folder spills
    public var meterMono = "level_gr"   // mono strip meter: level + GR, level on both, GR on both
    public var meterStereo = "lr"       // stereo: L/R, L/R with GR overlaid, louder side + GR
    public var meterRange = "full"      // compact: level in the green zone, GR in the yellow
    public var units = defaultUnits
    public var followFocus = "off"      // on: bank to the focused track when it is off the surface (EUCON-style)
    public var focusStrip = "off"       // on: the last strip always shows the focused track

    static let choices: [String: [String]] = ["bank_align": ["left", "right"], "sends_align": ["left", "right"],
        "meter_mono": ["level_gr", "level", "gr"], "meter_stereo": ["lr", "lr_gr", "sum_gr"], "meter_range": ["full", "compact"],
        "follow_focus": ["off", "on"], "focus_strip": ["off", "on"]]

    public init() {}

    init(_ json: [String: Any], path: String) throws {
        for (name, value) in json {
            if name == "units", let list = value as? [String] {
                _ = try Hardware(units: list)
                units = list
                continue
            }
            guard let choice = value as? String, Self.choices[name]?.contains(choice) == true else {
                throw ConfigError(description: "\(path): bad preference \(name)=\(value); allowed: \(Self.choices)")
            }
            switch name {
            case "bank_align": bankAlign = choice
            case "sends_align": sendsAlign = choice
            case "meter_mono": meterMono = choice
            case "meter_stereo": meterStereo = choice
            case "follow_focus": followFocus = choice
            case "focus_strip": focusStrip = choice
            default: meterRange = choice
            }
        }
    }
}
