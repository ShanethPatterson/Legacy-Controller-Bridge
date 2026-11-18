import DCommandKit
import Foundation
import Observation

/// The app's state: the profile being edited (saved and applied live), the selected control, and what the running
/// engine reports. One self-contained process: the engine runs inside the app.
@MainActor @Observable
final class AppModel {
    var profile: Profile { didSet { profileChanged() } }
    var snapshot = Bridge.Snapshot()
    var console: [String: UnitSnapshot] = [:]        // what each unit shows, mirrored from the engine
    var selection: ControlSpec?
    var simulating = false                           // clicks on the console press switches instead of selecting them
    var section: Page = .console
    private(set) var engineError: String?
    private var engine: Engine?
    static let profileURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DCommand/profile.json")

    private var loadFailed = false                   // never overwrite a profile that did not load

    init(runEngine: Bool = true) {
        do {
            profile = try Profile.load(FileManager.default.fileExists(atPath: Self.profileURL.path) ? Self.profileURL.path : nil)
        } catch {
            profile = Profile()
            (loadFailed, engineError) = (true, "\(Self.profileURL.path): \(error)")
        }
        if runEngine && !loadFailed { startEngine() }
    }

    private func startEngine() {
        do {
            let engine = try Engine(profile: profile)
            engine.onProfileChange = { [weak self] profile in MainActor.assumeIsolated { self?.profile = profile } }
            try engine.start()
            self.engine = engine
            Task { [weak self] in
                while let self, let engine = self.engine {
                    engine.read({ $0.snapshot }) { snap in MainActor.assumeIsolated { self.snapshot = snap } }
                    engine.console { units in MainActor.assumeIsolated { if self.console != units { self.console = units } } }
                    try? await Task.sleep(for: .milliseconds(Self.mirrorPollMS))
                }
            }
        } catch {
            engineError = "\(error)"
        }
    }

    private func profileChanged() {
        guard !loadFailed else { return }
        engine?.update(profile)
        try? FileManager.default.createDirectory(at: Self.profileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? profile.save(to: Self.profileURL.path)
    }

    func stop() { engine?.stop() }

    /// A folder on the Desktop with what a bug report needs: recent log, profile, what the console showed, the session
    /// summary. Nothing leaves the Mac; the user attaches it.
    func writeReport() throws -> URL {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let folder = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0].appendingPathComponent("DCommand report \(stamp)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Log.recent.joined().write(to: folder.appendingPathComponent("log.txt"), atomically: true, encoding: .utf8)
        try profile.save(to: folder.appendingPathComponent("profile.json").path)
        let console = self.console.mapValues { unit in
            ["texts": Dictionary(uniqueKeysWithValues: unit.texts.map { (String(format: "%02x/%02x", $0.key.a, $0.key.b), $0.value) }),
             "leds": Dictionary(uniqueKeysWithValues: unit.leds.map { (String(format: "%02x/%02x", $0.key.a, $0.key.b), $0.value) }),
             "faders": Dictionary(uniqueKeysWithValues: unit.faders.map { (String($0.key), $0.value) })] as [String: Any]
        }
        let summary: [String: Any] = ["connected": snapshot.connected, "tracks": snapshot.tracks, "track_names": snapshot.trackNames,
                                      "soft_keys": snapshot.softkeyLabels, "plug_ins": Array(snapshot.pluginParameters.keys)]
        for (name, value) in [("console.json", console as Any), ("session.json", summary)] {
            try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appendingPathComponent(name))
        }
        return folder
    }

    /// On-screen console input, handled exactly as the hardware's.
    func simulate(_ event: Event) { engine?.simulate(event) }
    static let mirrorPollMS = 100

    /// The binding of the selected control, read and written through the profile.
    func binding(for control: ControlSpec) -> SwitchBinding? {
        switch control.target {
        case .main(let address): profile.main[address]
        case .strip(let switchB): profile.strip[switchB]
        case .none: nil
        }
    }

    func setBinding(_ binding: SwitchBinding?, for control: ControlSpec) {
        switch control.target {
        case .main(let address): profile.main[address] = binding
        case .strip(let switchB): profile.strip[switchB] = binding
        case .none: break
        }
    }

    /// Stock D-Command switch behaviour; layouts and preferences stay.
    func restoreDefaults() { (profile.main, profile.strip) = (Profile.defaultMain, Profile.defaultStrip) }
}

enum Page: String, CaseIterable, Identifiable {
    case console = "Console", layouts = "Fader layouts", softkeys = "Soft keys", plugins = "Plug-in maps"
    case metering = "Metering", preferences = "Preferences"
    var id: String { rawValue }
}
