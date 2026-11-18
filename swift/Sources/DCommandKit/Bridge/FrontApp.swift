import Foundation

/// The frontmost macOS application's name, from the built-in `lsappinfo` (no Accessibility/Automation permission
/// needed; EuControl only names EUCON apps and reports everything else as "Connected").
public enum FrontApp {
    public static func name() -> String? {
        guard let asn = run("front"), !asn.isEmpty, let info = run("info", "-only", "name", asn),
              let start = info.range(of: "\"LSDisplayName\"=\"")?.upperBound,
              let end = info[start...].firstIndex(of: "\"") else { return nil }
        return String(info[start..<end])
    }

    /// Call onChange with the front app's name whenever it changes, polling every frontAppPollS on `queue`.
    public static func watch(on queue: DispatchQueue, _ onChange: @escaping @Sendable (String) -> Void) {
        Watcher(queue: queue, onChange: onChange).poll()
    }

    /// Confined to its queue.
    private final class Watcher: @unchecked Sendable {
        let queue: DispatchQueue, onChange: @Sendable (String) -> Void
        var last: String?
        init(queue: DispatchQueue, onChange: @escaping @Sendable (String) -> Void) { (self.queue, self.onChange) = (queue, onChange) }
        func poll() {
            queue.async { [self] in
                if let name = FrontApp.name(), name != last { last = name; onChange(name) }
                queue.asyncAfter(deadline: .now() + frontAppPollS) { [self] in poll() }
            }
        }
    }

    private static func run(_ args: String...) -> String? {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        process.arguments = args
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()
        return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
