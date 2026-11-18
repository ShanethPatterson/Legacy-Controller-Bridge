/// The connected console units, left to right, and the strips they add up to. A new surface (e.g. D-Control) is a
/// new unitStrips entry.

public struct Strip: Hashable, Sendable {
    public let unit: String, index: Int
    public init(_ unit: String, _ index: Int) { (self.unit, self.index) = (unit, index) }
}

public struct ConfigError: Error, CustomStringConvertible { public let description: String }

public struct Hardware: Sendable {
    public let units: [String]
    public let strips: [Strip]
    /// The unit with the global controls, sections and soft keys, if any.
    public let main: String?

    public init(units: [String] = defaultUnits) throws {
        let unknown = units.filter { unitStrips[$0] == nil }
        guard unknown.isEmpty else {
            throw ConfigError(description: "unknown console units \(unknown); known: \(unitStrips.keys.sorted())")
        }
        self.units = units
        strips = units.flatMap { unit in (0..<unitStrips[unit]!).map { Strip(unit, $0) } }
        main = units.first(where: mainUnitModels.contains)
    }

    public func stripsOn(_ unit: String) -> Int { units.contains(unit) ? unitStrips[unit]! : 0 }
    public func index(_ strip: Strip) -> Int { strips.firstIndex(of: strip)! }
}
