import Foundation
import Testing
@testable import DCommandKit

@Suite struct ProfileFiles {
    @Test func saveWritesChangesOnlyAndLoadsBackTheSame() throws {
        var profile = Profile()
        profile.main[Address(0x1E, 0x05)] = SwitchBinding([.press: .softkeyLabel("Save"), .hold: .softkeyLabel("Cancel")])
        profile.main[soloClear] = nil                                              // a default removed
        profile.strip[switchSelect] = SwitchBinding([.press: .track(.select)])            // default double dropped
        profile.prefs.sendsAlign = "left"
        profile.layouts = [FaderLayout(name: "Drums + Vox", tracks: ["Kick", nil, "Snare"])]
        profile.pluginMaps = ["IVORY5": [KnobRole(band: "LF", "q"): "Lo_Q"], "Compassion": [KnobRole("attack"): "Attack"]]
        #expect(profile.changes == 3)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("profile-\(UUID()).json").path
        try profile.save(to: path)
        let back = try Profile.load(path)
        #expect(back.main == profile.main && back.strip == profile.strip && back.prefs == profile.prefs)
        #expect(back.layouts == profile.layouts && back.pluginMaps == profile.pluginMaps)
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
        #expect((json["main_unit"] as! [String: Any]).count == 2)                 // only the two changed switches
    }

    @Test func actionNamesRoundTrip() {
        for name in Action.names + ["softkey:Save", "softkey.02.0e", "layout.3", "layout.store.2", "softkey.page.1"] {
            #expect(Action(name)?.name == name, "\(name)")
        }
        #expect(Action("layout.0") == nil && Action("softkey.page.x") == nil)
    }

    @Test func everyDefaultBindingHasAName() {                         // the app labels controls with Action.name
        let actions = (Profile.defaultMain.values.map(\.actions) + Profile.defaultStrip.values.map(\.actions)).flatMap(\.values)
        for action in actions where !Action.names.contains(where: { Action($0) == action }) {
            switch action {
            case .softkey, .softkeyLabel, .layout, .layoutStore, .softkeyPage: continue   // named by format
            default: Issue.record("\(action) has no name")
            }
        }
    }

    @Test func pythonStyleFileLoads() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("py-\(UUID()).json").path
        let file = #"{"main_unit": {"18/06": {"press": "transport.play", "double": "transport.stop"}, "10/2e": "none"}, "#
            + #""strip": {"43": "track.mute"}, "prefs": {"bank_align": "right", "units": ["D-CMD-M"]}}"#
        try Data(file.utf8).write(to: URL(fileURLWithPath: path))
        let p = try Profile.load(path)
        #expect(p.main[Address(0x18, 0x06)]?.actions[.double] == .transport(transportStop) && p.main[soloClear] == nil)
        #expect(p.strip[switchSelect]?.actions[.press] == .track(.mute) && p.prefs.units == ["D-CMD-M"] && p.prefs.bankAlign == "right")
        #expect(throws: ConfigError.self) {
            try Data(#"{"main_unit": {"18/06": "fly"}}"#.utf8).write(to: URL(fileURLWithPath: path))
            _ = try Profile.load(path)
        }
    }
}
