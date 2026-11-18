// D-Command <-> Pro Tools bridge (Swift port of `python -m bridge`): emulate an Avid Control EUCON surface for
// EuControl and drive the console over raw Ethernet.
//   dcommand [--mapping profile.json] [--dump captures/run/dumpN.bin] [--port 50777]
import DCommandKit
import Foundation

private func option(_ name: String) -> String? {
    guard let i = CommandLine.arguments.firstIndex(of: name), i + 1 < CommandLine.arguments.count else { return nil }
    return CommandLine.arguments[i + 1]
}

@main
enum DCommand {
    static func main() { run() }

    /// Everything runs on the engine queue (and signals on the main queue); nothing here needs the main actor.
    nonisolated static func run() -> Never {
        let profile: Profile, hardware: Hardware
        do {
            profile = try Profile.load(option("--mapping"))
            hardware = try Hardware(units: profile.prefs.units)
        } catch {
            FileHandle.standardError.write(Data("dcommand: \(error)\n".utf8))
            exit(2)
        }

        let engine = DispatchQueue(label: "engine")
        let surface = EuconSurface(dumpPath: option("--dump"))
        let server = EuconServer(surface: surface, queue: engine)
        let worker = ConsoleWorker(units: hardware.units)
        let bridge = Bridge(surface: surface, profile: profile, hardware: hardware,
                            schedule: { delay, work in
                                let item = DispatchWorkItem(block: work)
                                engine.asyncAfter(deadline: .now() + delay, execute: item)
                                return { item.cancel() }
                            },
                            worker: worker.command)
        worker.onEvent = { event in engine.async { bridge.fromConsole(event) } }

        func every(_ seconds: Double, _ work: @escaping () -> Void) -> DispatchSourceTimer {
            let timer = DispatchSource.makeTimerSource(queue: engine)
            timer.schedule(deadline: .now(), repeating: seconds)
            timer.setEventHandler(handler: work)
            timer.resume()
            return timer
        }

        engine.sync {
            do { try server.start(port: UInt16(option("--port") ?? "") ?? euconPort) } catch {
                Log.write(.error, "bridge", "cannot listen: \(error)")
                exit(1)
            }
        }
        let timers = [every(statusRefreshS) { bridge.refreshStatus() }, every(blinkHalfPeriodS) { bridge.tick() }]
        FrontApp.watch(on: DispatchQueue(label: "front-app")) { name in engine.async { bridge.showFrontApp(name) } }
        worker.start()

        let signals = [SIGINT, SIGTERM].map { sig in
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                Log.write(.info, "bridge", "stopping")
                worker.stopAndWait()                       // releases the console units
                engine.sync { server.stop() }
                exit(0)
            }
            source.resume()
            return source
        }
        withExtendedLifetime((timers, signals)) { dispatchMain() }
    }
}
