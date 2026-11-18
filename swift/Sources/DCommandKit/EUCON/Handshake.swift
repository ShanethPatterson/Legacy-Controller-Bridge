/// The surface handshake, built rather than replayed (docs/handshake-synthesis.md): greeting, the 80-byte identity
/// reply with our surface ID and IP filled in, and the fixed state records the iPad sends at connect.

public let surfaceNamePrefix = "Avid Control-"   // descriptor/instance names: prefix + last 2 ID bytes in hex (E1)
public let bridgeLMAC = Bytes(hex: "0244434d4401") // locally administered surface ID for the bridge
public let ipadLMAC = Bytes(hex: "673399cce6f3")   // iPad surface ID seen in TXT lmac and the 0x0b reply (E1, E2)

public enum Handshake {
    public static let greeting = Bytes(hex: "00031c0000000000")
    /// The user's own iPad reply (E1/E2) as data; bytes 32..79 vary between iPad sessions and are kept as captured.
    public static let replyTemplate = Bytes(hex: "0b5466070000005000151000000000ff673399cce6f30100c000027c00000000"
        + "6863242d010000004063242d0100000038922d2e01000000a85d166b000003ff0000306b01000000f87ad00401000000")
    /// Without these EuControl meters every track with verbose 0x87 messages instead of 9a containers (bisection
    /// 2026-11-17); none carries a session-specific id.
    public static let initState = ["0005750000000001", "00056a0000000001", "0003110100000000", "0003120100000000",
                                   "0005c90800000000", "0005c92800000002", "0013a10000000002", "0013a40000000001",
                                   "0003110100000001"].map { Bytes(hex: $0) }
    static let lmacOffset = 16, ipOffset = 24

    public static func reply(lmac: Bytes, ip: Bytes) -> Bytes {
        var reply = replyTemplate
        reply.replaceSubrange(lmacOffset..<lmacOffset + 6, with: lmac)
        reply.replaceSubrange(ipOffset..<ipOffset + 4, with: ip)
        return reply
    }
}

public func surfaceName(_ lmac: Bytes) -> String { surfaceNamePrefix + lmac.suffix(2).hex.uppercased() }
