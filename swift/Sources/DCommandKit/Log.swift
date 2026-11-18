import Foundation

/// Terminal logging in the Python bridge's format: "time LEVEL category message" on stderr.
public enum Log {
    nonisolated(unsafe) public static var minimumLevel = Level.info
    public enum Level: Int, Comparable, Sendable {
        case debug, info, warning, error
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss,SSS"
        return f
    }()
    private static let lock = NSLock()
    nonisolated(unsafe) private static var recentLines: [String] = []
    private static let keptLines = 5000                   // for a problem report

    /// The latest lines, oldest first.
    public static var recent: [String] { lock.lock(); defer { lock.unlock() }; return recentLines }

    public static func write(_ level: Level, _ category: String, _ message: @autoclosure () -> String) {
        guard level >= minimumLevel else { return }
        lock.lock()
        defer { lock.unlock() }
        let line = "\(formatter.string(from: Date())) \(String(describing: level).uppercased()) \(category) \(message())\n"
        FileHandle.standardError.write(Data(line.utf8))
        recentLines.append(line)
        if recentLines.count > keptLines { recentLines.removeFirst(recentLines.count - keptLines) }
    }
}

public func monotonic() -> Double { ProcessInfo.processInfo.systemUptime }
