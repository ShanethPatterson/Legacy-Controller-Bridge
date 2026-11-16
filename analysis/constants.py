"""Shared constants for the capture analysis tools."""

# --- L2 ---
VLAN_TPIDS = (0x8100, 0x88A8)          # 802.1Q, 802.1ad
MAX_8023_LENGTH = 1500                 # ethertype field <= this means 802.3 length, not a type
BROADCAST_MAC = "ff:ff:ff:ff:ff:ff"
ETH_MIN_PAYLOAD = 46                   # frames shorter than this are padded on the wire

ETHERTYPE_IPV4 = 0x0800
ETHERTYPE_IPV6 = 0x86DD
ETHERTYPE_DCMD = 0x885F                # observed carrying D-Command traffic (see docs/protocol-dcommand.md)

ETHERTYPE_NAMES = {
    ETHERTYPE_IPV4: "IPv4",
    0x0806: "ARP",
    ETHERTYPE_IPV6: "IPv6",
    0x88CC: "LLDP",
    ETHERTYPE_DCMD: "dcmd?",
}

# --- L3/L4 ---
IP_PROTO_NAMES = {1: "ICMP", 2: "IGMP", 6: "TCP", 17: "UDP", 58: "ICMPv6"}

# Well-known discovery / service-announcement traffic, keyed by (ip_proto, port).
DISCOVERY_PORTS = {
    (17, 5353): "mDNS/Bonjour",
    (17, 1900): "SSDP",
    (17, 137): "NetBIOS-NS",
    (17, 138): "NetBIOS-DGM",
    (17, 67): "DHCP",
    (17, 68): "DHCP",
    (17, 5355): "LLMNR",
}
DISCOVERY_ETHERTYPES = {0x88CC: "LLDP"}
LLC_STP_SAP = 0x42

# --- Periodicity (inventory.py) ---
PERIODIC_MIN_PACKETS = 4               # need at least this many to call a flow periodic
PERIODIC_MAX_CV = 0.25                 # inter-arrival stddev/mean below this => periodic
KEEPALIVE_MAX_DISTINCT_SIZES = 2       # periodic + few payload sizes => keepalive-like

# --- Entropy verdicts (entropy.py) ---
ENTROPY_MIN_BYTES = 256                # below this, entropy is too biased to judge
ENTROPY_ENCRYPTED = 7.8                # bits/byte; near-uniform
ENTROPY_COMPRESSED = 7.0
PRINTABLE_PLAINTEXT_RATIO = 0.6
MIN_STRING_LEN = 4
TOP_STRINGS = 8
HEADER_PROBE_BYTES = 32                # how far into each payload to look for constant bytes
CONSTANT_BYTE_RATIO = 0.9              # byte position counts as "constant" if this share agree
LENGTH_PREFIX_MIN_SHARE = 0.9          # share of packets a length-prefix candidate must explain
LENGTH_PREFIX_MAX_OFFSET = 4
TLV_MIN_SHARE = 0.8

COMPRESSION_MAGIC = {
    b"\x78\x01": "zlib", b"\x78\x5e": "zlib", b"\x78\x9c": "zlib", b"\x78\xda": "zlib",
    b"\x1f\x8b": "gzip",
    b"\x28\xb5\x2f\xfd": "zstd",
    b"\x04\x22\x4d\x18": "lz4",
}
TLS_CONTENT_TYPES = range(0x14, 0x18)  # change_cipher_spec .. application_data
TLS_MAJOR_VERSION = 0x03

# --- Diff (diff.py) ---
HEXDUMP_WIDTH = 16
VALUE_FIELD_WIDTHS = (1, 2, 4)
EPHEMERAL_PORT_MIN = 49152             # IANA/macOS dynamic range; normalized away when matching flows across captures
MAX_ROWS_PER_GROUP = 12                # packets shown per (flow, length) group in aligned dumps
MAX_FIELD_CANDIDATES = 8               # narrowest-first; duplicates of a narrower reading are dropped
TLV_HEADER_SKIPS = (0, 2, 4, 8, 16)     # candidate fixed-header sizes before a TLV run

# --- D-Command decoding (dcmd.py) — field layout per docs/protocol-dcommand.md ---
DCMD_HEADER_LEN = 16
DCMD_TYPE_DATA = 0x00
DCMD_TYPE_ACK = 0xA0
DCMD_ANNOUNCE_TYPES = (0xE0, 0xE1)
DCMD_ANNOUNCE_NAME_OFFSET = 24         # body offset of NUL-terminated unit name
DCMD_KIND_TEXT = 0x05
DCMD_KIND_ENCODER = 0x02
DCMD_ENCODER_LEN = 5
DCMD_ENCODER_BIAS = 0x40
SYSEX_START = 0xF0

# --- Live capture (cut.py) ---
LIVE_CAPTURE = "captures/live.pcap"    # tcpdump -U -w target
LIVE_MAX_HOST_LINES = 40                # host->unit lines printed per cut; unit->host lines are never capped
DCMD_KIND_FADER_POS = 0x01             # unit->host, 10-bit position = hi << 2 | lo
DCMD_KIND_FADER_MOTOR = 0x03           # host->unit motor target, same encoding
DCMD_FADER_LEN = 6
DCMD_TYPE_METER = 0x02                 # own seq space, not acked
DCMD_METER_HEADER_LEN = 4              # body bytes before the first strip slot (06 04 7d 00 in all captures)
DCMD_METER_STRIP_STRIDE = 16           # [bar u32 BE][peak-hold u32 BE][8 bytes unknown]

# --- EUCON sync search (eucon.py); the framing table itself lives in bridge/eucon/framing.py ---
EUCON_SYNC_PROBE_BYTES = 4096          # how far to search for a message boundary in a mid-stream capture
EUCON_SYNC_MIN_RUN = 2000              # bytes a candidate boundary must walk cleanly to be accepted
