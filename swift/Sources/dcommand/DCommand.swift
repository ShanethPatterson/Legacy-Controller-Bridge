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

    nonisolated static func run() -> Never {
        let engine: Engine
        do {
            engine = try Engine(profile: try Profile.load(option("--mapping")), dumpPath: option("--dump"))
            try engine.start(port: UInt16(option("--port") ?? "") ?? euconPort)
        } catch {
            FileHandle.standardError.write(Data("dcommand: \(error)\n".utf8))
            exit(2)
        }
        let signals = [SIGINT, SIGTERM].map { sig in
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                Log.write(.info, "bridge", "stopping")
                engine.stop()
                exit(0)
            }
            source.resume()
            return source
        }
        withExtendedLifetime(signals) { dispatchMain() }
    }
}
