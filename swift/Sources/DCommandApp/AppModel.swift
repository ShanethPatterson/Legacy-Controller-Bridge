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
