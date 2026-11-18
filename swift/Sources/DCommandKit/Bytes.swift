/// Byte helpers for the wire formats: big-endian integers and hex, as Python's struct "!" and bytes.fromhex.
public typealias Bytes = [UInt8]

extension Array where Element == UInt8 {
    public init(hex: String) {
        let nibbles = hex.compactMap { $0.hexDigitValue }.map(UInt8.init)
        self = stride(from: 0, to: nibbles.count - 1, by: 2).map { nibbles[$0] << 4 | nibbles[$0 + 1] }
    }

    public var hex: String { map { String(format: "%02x", $0) }.joined() }

    public func u16(at i: Int) -> UInt16 { UInt16(self[i]) << 8 | UInt16(self[i + 1]) }

    public func u32(at i: Int) -> UInt32 {
        UInt32(self[i]) << 24 | UInt32(self[i + 1]) << 16 | UInt32(self[i + 2]) << 8 | UInt32(self[i + 3])
    }

    public func i32(at i: Int) -> Int32 { Int32(bitPattern: u32(at: i)) }

    public mutating func append(u16 value: UInt16) { append(contentsOf: [UInt8(value >> 8), UInt8(value & 0xFF)]) }

    public mutating func append(u32 value: UInt32) {
        append(contentsOf: [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)])
    }

    /// Latin-1 text after its u32 BE length at `i`.
    public func string(at i: Int) -> String { latin1String(slice(i + 4, i + 4 + Int(u32(at: i)))) }

    /// Bytes from `start` up to `end`, clamped like a Python slice.
    public func slice(_ start: Int, _ end: Int) -> Bytes {
        let lo = Swift.min(Swift.max(start, 0), count), hi = Swift.min(Swift.max(end, lo), count)
        return Bytes(self[lo..<hi])
    }
}

/// Latin-1 text for the 6-character cells (characters outside Latin-1 become "?").
func latin1(_ s: String) -> Bytes { s.unicodeScalars.map { $0.value < 256 ? UInt8($0.value) : 0x3F } }

func latin1String(_ b: Bytes) -> String { String(String.UnicodeScalarView(b.map { Unicode.Scalar($0) })) }
