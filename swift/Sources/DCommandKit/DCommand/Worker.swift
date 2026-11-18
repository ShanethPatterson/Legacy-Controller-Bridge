import Foundation

/// D-Command session on its own thread (BPF I/O blocks). Events go out through a callback; commands come in
/// through a locked queue and are applied to each unit's desired state before the next sync.
public final class ConsoleWorker: @unchecked Sendable {
    public typealias Command = (UnitState) -> Void
    public let units: [String]
    /// Desired state per unit, kept even while a unit is absent: commands update it in place (latest value wins), so
    /// nothing queues up for a unit that is off or unplugged, and a unit that appears is repainted from it on claim.
    public let states: [String: UnitState]
    public var onEvent: (Event) -> Void = { _ in }       // set before start(); called on the console thread
    private let makeIO: () throws -> FrameIO
    private let lock = NSLock()
    private var commands: [(String, Command)] = []
    private var stopping = false
    private var thread: Thread?
    private let finished = DispatchSemaphore(value: 0)
    private let wake = DispatchSemaphore(value: 0)      // ends a retry wait early when stopping
    private static let pollS = 0.01               // receive window per loop; also bounds command latency

    public init(units: [String], makeIO: @escaping () throws -> FrameIO = { try RawSocket(interface: interfaceName) }) {
        self.units = units
        self.makeIO = makeIO
        states = Dictionary(uniqueKeysWithValues: units.map { ($0, UnitState()) })
    }

    public func command(_ unit: String, _ fn: @escaping Command) {
        lock.withLock { commands.append((unit, fn)) }
    }

    public func start() {
        let thread = Thread { [self] in run() }
        thread.name = "dcmd"
        self.thread = thread
        thread.start()
    }

    public func stop() {
        lock.withLock { stopping = true }
        wake.signal()
    }

    /// Stop, and wait for the units to be released (best effort, like the Python bridge's 5 s join).
    public func stopAndWait(timeout: Double = 5) {
        stop()
        if thread != nil { _ = finished.wait(timeout: .now() + timeout) }
    }
    private var isStopping: Bool { lock.withLock { stopping } }

    func run() {
        defer { finished.signal() }
        var console: Console?, missingLogged = false
        while !isStopping {
            let io: FrameIO
            do { io = try makeIO() } catch {
                if !missingLogged {
                    Log.write(.warning, "dcmd", "\(interfaceName) unavailable (\(error)); retrying every \(Int(interfaceRetryS)) s")
                    missingLogged = true
                }
                _ = wake.wait(timeout: .now() + interfaceRetryS)
                continue
            }
            missingLogged = false
            if let console {                             // the adapter came back: reclaim and repaint every unit
                console.io = io
                console.units.values.forEach { $0.claimed = false }
                Log.write(.info, "dcmd", "\(interfaceName) is back; reclaiming")
            } else {
                console = Console(io: io)
            }
            do { try serve(console!) } catch {           // e.g. ENXIO when the USB Ethernet adapter drops
                Log.write(.warning, "dcmd", "\(interfaceName) failed (\(error)); reopening in \(Int(interfaceRetryS)) s")
                _ = wake.wait(timeout: .now() + interfaceRetryS)
            }
            io.close()
        }
    }

    func serve(_ console: Console) throws {
        var nextClaim = Dictionary(uniqueKeysWithValues: units.map { ($0, 0.0) })
        while !isStopping {
            try console.pump(Self.pollS)
            let byMAC = Dictionary(console.units.values.map { ($0.mac, $0.name) }, uniquingKeysWith: { a, _ in a })
            for msg in console.events { decodeEvents(unit: byMAC[msg.src] ?? "?", msg).forEach(onEvent) }
            console.events.removeAll()
            let queued = lock.withLock { () -> [(String, Command)] in defer { commands = [] }; return commands }
            for (name, fn) in queued { if let state = states[name] { fn(state) } }
            for name in units {
                guard let unit = console.units[name] else {   // appears once it has announced itself
                    states[name]!.pending = []                 // the claim repaints everything from the state anyway
                    continue
                }
                unit.state = states[name]!
                if !unit.claimed && monotonic() < nextClaim[name]! { continue }
                do { try console.sync(unit) } catch let e as TimeoutError {   // claims (or reclaims + repaints) as needed
                    Log.write(.warning, "dcmd", "\(name): \(e); retrying in \(Int(reclaimBackoffS)) s")
                    unit.claimed = false
                    nextClaim[name] = monotonic() + reclaimBackoffS
                }
            }
            try console.keepaliveDue()
        }
        for name in units { if let unit = console.units[name], unit.claimed { console.release(unit) } }
    }
}
