/// EuControl's soft keys as it reports them (label, light), so a console switch maps to a key by name and its LED
/// follows that key's light. Keys are (bank, key): bank 03 = the 12-key set, bank 02 = the 24-key grid's current page.

public struct SoftKey: Hashable, Sendable {
    public let bank: UInt8, key: UInt8
    public init(_ bank: UInt8, _ key: UInt8) { (self.bank, self.key) = (bank, key) }
}

func normalizeLabel(_ label: String) -> String { label.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased() }

public struct SoftKeys: Sendable {
    public var labels: [SoftKey: String] = [:]
    public var unlit: [SoftKey: Bool] = [:]
    public var gridPage: UInt32?

    public func find(_ label: String) -> SoftKey? {
        let wanted = normalizeLabel(label)
        return labels.filter { normalizeLabel($0.value) == wanted }.keys.min { ($0.bank, $0.key) < ($1.bank, $1.key) }
    }

    public func lit(_ label: String) -> Bool { find(label).map { unlit[$0] == false } ?? false }
}
