import Foundation

/// The whole bridge running: one engine queue for the bridge logic and EUCON I/O, the console worker thread hopping
/// events onto it, the status and tick timers, Bonjour, and the front-app watcher. Used by the CLI and the app.
public final class Engine: @unchecked Sendable {
    public let queue = DispatchQueue(label: "engine")
    public let bridge: Bridge
    private let server: EuconServer
    private let worker: ConsoleWorker
    private var timers: [DispatchSourceTimer] = []
    private let mirror: [String: UnitState]            // what the console shows, kept on the engine queue for the app

    public init(profile: Profile, dumpPath: String? = nil) throws {
        let hardware = try Hardware(units: profile.prefs.units)
        let surface = EuconSurface(dumpPath: dumpPath)
        server = EuconServer(surface: surface, queue: queue)
        worker = ConsoleWorker(units: hardware.units)
        let mirror = Dictionary(uniqueKeysWithValues: hardware.units.map { ($0, UnitState()) })
        self.mirror = mirror
        let queue = queue, worker = worker
        bridge = Bridge(surface: surface, profile: profile, hardware: hardware,
                        schedule: { delay, work in
                            let item = DispatchWorkItem(block: work)
                            queue.asyncAfter(deadline: .now() + delay, execute: item)
                            return { item.cancel() }
                        },
                        worker: { unit, fn in
                            worker.command(unit, fn)
                            if let state = mirror[unit] { fn(state); state.pending.removeAll() }
                        })
        worker.onEvent = { [bridge] event in queue.async { bridge.fromConsole(event) } }
        bridge.onProfileChange = { [weak self] profile in
            DispatchQueue.main.async { self?.onProfileChange(profile) }
        }
    }

    /// The engine changed the profile itself (a layout stored from the console); delivered on the main queue.
    public var onProfileChange: (Profile) -> Void = { _ in }

    public func start(port: UInt16 = euconPort) throws {
        try queue.sync { try server.start(port: port) }
        timers = [every(statusRefreshS) { [bridge] in bridge.refreshStatus() },
                  every(blinkHalfPeriodS) { [bridge] in bridge.tick() }]
        FrontApp.watch(on: DispatchQueue(label: "front-app")) { [queue, bridge] name in queue.async { bridge.showFrontApp(name) } }
        worker.start()
    }

    /// Releases the console units (waits for them) and closes EuControl's connections.
    public func stop() {
        timers.forEach { $0.cancel() }
        worker.stopAndWait()
        queue.sync { server.stop() }
    }

    /// Run `work` on the engine queue (where the bridge lives) and hand its result back on the main queue.
    public func read<T: Sendable>(_ work: @escaping @Sendable (Bridge) -> T, then done: @escaping @Sendable (T) -> Void) {
        queue.async { [bridge] in
            let value = work(bridge)
            DispatchQueue.main.async { done(value) }
        }
    }

    /// The console as the bridge drives it, unit by unit (the on-screen console mirrors the hardware).
    public func console(then done: @escaping @Sendable ([String: UnitSnapshot]) -> Void) {
        read({ [self] _ in mirror.mapValues(\.snapshot) }, then: done)   // the mirror is engine-queue state
    }

    /// Console input from the on-screen console: the same path as the hardware's.
    public func simulate(_ event: Event) { queue.async { [bridge] in bridge.fromConsole(event) } }

    public func update(_ profile: Profile) { queue.async { [bridge] in bridge.profile = profile } }

    private func every(_ seconds: Double, _ work: @escaping () -> Void) -> DispatchSourceTimer {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: seconds)
        timer.setEventHandler(handler: work)
        timer.resume()
        return timer
    }
}
