// Bridge constants, ported from bridge/constants.py (protocol facts cite docs/protocol-dcommand.md and
// docs/protocol-eucon.md). Names follow the Python ones in lower camel case.

// MARK: - Network
public let interfaceName = "en11"            // the Pro Tools Mac's access-port interface to the console switch
public let broadcastMAC = Bytes(repeating: 0xFF, count: 6)
public let ethertypeDCmd: UInt16 = 0x885F

// MARK: - D-Command framing
public let headerLen = 16                    // len u16, checksum u16, seq u32, ack u32, reserved u16, type u8, count u8
public let typeData: UInt8 = 0x00
public let typeMeter: UInt8 = 0x02
public let typeAck: UInt8 = 0xA0
public let typeDiscover: UInt8 = 0xB0
public let typeAnnounceUnclaimed: UInt8 = 0xE0
public let typeAnnounceClaimed: UInt8 = 0xE1
public let typeClaim: UInt8 = 0xE2
public let typeRelease: UInt8 = 0xE3
public let announceNameOffset = 24           // body offset of the NUL-terminated unit name
public let firstDataSeq: UInt32 = 2          // claim uses seq 1; data starts at 2 (S3)

// MARK: - Session timing
public let keepaliveIntervalS = 30.0         // host sends an empty data message per unit (S4)
public let ackTimeoutS = 0.25
public let maxRetries = 4
public let discoveryTimeoutS = 12.0          // unit announces every 5–9 s

// MARK: - Records (kind, len)
public let kindSwitch: UInt8 = 0x00          // LED out / switch+touch in; [kind][5][a][b][0|1]
public let kindFaderPos: UInt8 = 0x01        // unit->host position, 10-bit = hi << 2 | lo
public let kindFaderMotor: UInt8 = 0x03      // host->unit motor target
public let kindRing: UInt8 = 0x04            // u32 one-hot LED ring
public let kindText: UInt8 = 0x05            // [flag][6 chars]
public let kindSegments: UInt8 = 0x02        // 7-segment display: [dot mask][8 glyphs, rightmost digit first]
// Main-unit counter: dot mask bits count from the LEFT display position, the dot drawn right of that digit
// (PT's 0x14 = "0.00.121"). CONFIRMED (PT's writes; webcam 15:53).
public let counterAddr: (UInt8, UInt8) = (0x14, 0x00)
public let counterDigits = 8
public let sevenSegment: [Character: UInt8] = ["0": 0x7E, "1": 0x30, "2": 0x6D, "3": 0x79, "4": 0x33, "5": 0x5B,
                                               "6": 0x5F, "7": 0x70, "8": 0x7F, "9": 0x7B, "-": 0x01]   // "-" HYPOTHESIS
public let counterSeparators: Set<Character> = [":", ".", "|"]

public let textCellChars = 6
public let textFlagOn: UInt8 = 0x01

// MARK: - Meters (type 0x02 to a 16-strip unit)
public let meterHeader = Bytes(hex: "06047d00")   // constant in every capture; meaning unknown
public let meterStrips = 16
public let meterSlotLen = 16                 // [left bar][left peak][right bar][right peak], u32 BE each

// MARK: - Input records (unit -> host)
public let kindEncoder: UInt8 = 0x02         // [kind][5][a][b][0x40 + delta]
public let encoderBias = 0x40
public let encoderRecordLen = 5
public let switchRecordLen = 5
public let faderRecordLen = 6
public let faderTouchB: UInt8 = 0x00         // switch b=0x00 at a=strip is the fader touch sensor
public let faderMax = 1023

// MARK: - Touch-sensitive knobs (touch arrives as a switch at the knob's own address)
public let stripKnobUpper: UInt8 = 0x0C, stripKnobLower: UInt8 = 0x0D   // echo test 12:10–12:15
public let stripKnobRows: Set<UInt8> = [stripKnobUpper, stripKnobLower]
public let sectionKnobs: [UInt8: Set<UInt8>] = [   // addr_a -> addr_b set, from PT ring writes in S2
    0x1A: [0x1A, 0x24, 0x28, 0x29, 0x2B, 0x2C, 0x2D, 0x33, 0x34, 0x35, 0x3B, 0x3C],   // EQ
    0x1B: [0x1F, 0x22, 0x25, 0x26, 0x27, 0x2A],                                         // Dynamics
]

// MARK: - Fader taper: (dB, D-Command position, EUCON value). PT's readouts on each protocol; 0 dB on the
// D-Command is 772 (S6). The first anchor is -inf.
public let taperAnchors: [(db: Double?, dcmd: Int, eucon: Int)] = [
    (nil, 0, 0),
    (-60, 84, 70), (-40, 144, 135), (-30, 196, 256), (-20, 301, 380), (-15, 399, 441),
    (-10, 522, 524), (-6, 622, 614), (-3, 697, 682), (0, 772, 750), (3, 836, 818),
    (6, 901, 886), (9, 962, 955), (12, 1023, 1023),
]
// Send level knob 0..999 against the EUCON fader scale: -inf = 0, 0 dB = 751 (E10), top = 999. Between those,
// HYPOTHESIS: the send follows the fader's dB law.
public let sendKnobAnchors: [(fader: Int, send: Int)] = [(0, 0), (750, 751), (1023, 999)]

// MARK: - EQ / DYN sections (main unit)
public let eqSection: UInt8 = 0x1A
public let dynSection: UInt8 = 0x1B
public let sectionMeterAddr: UInt8 = 0x7D
public let kindEQMeter: UInt8 = 0x0A, kindDYNMeter: UInt8 = 0x0B
public let sectionOutputScaleDB: [Double] = [-42, -30, -18, -12, -6, -3, -1, 0]   // bit 0 upward (panel labels)
public let sectionGRScaleDB: [Double] = [0, 1, 2, 3, 5, 7, 10, 20]   // bit 31 downward; "0" lit while active
public let sectionGRShift = 24

// MARK: - Meters (EUCON 0x9a/01 containers -> D-Command meter frames)
public let meterContainerLead: UInt8 = 0x9A, meterContainerSub: UInt8 = 0x01
public let meterRecordLen: [UInt8: Int] = [0x01: 20, 0x02: 24, 0x03: 28]   // 10 01 mono, 10 02 stereo, 10 03 GR
public let meterRecordLead: UInt8 = 0x10
public let grObjectBase: UInt32 = 0x1000_0000   // 10 03 record object = base + channel object
public let grUnity = 255                     // 10 03 value at 0 dB reduction (E8)
public let grUnitsPerDB = 5.15               // E8: ~152 at -20 dB GR; HYPOTHESIS beyond the two measured points
// dB -> lit segments, from steady-tone tests (-40->3, -20->10, -16->13, -6->23); 0 dBFS lights every segment below Clip.
public let meterSegmentAnchors: [(db: Double, segments: Int)] = [(-60, 1), (-40, 3), (-20, 10), (-16, 13), (-6, 23), (0, 31)]
public let meterClipBit = 31
public let grTopBit = 30                     // gain reduction lights downward from just below Clip
// Colour zones (manual p.7 meter drawing; -6 dB lights 23 segments): bits 0-22 green, 23-30 yellow.
public let meterGreenSegments = 23, meterYellowSegments = 8
// 9a 01 level samples: 10 01 (mono) one field at record offset 16, 10 02 (stereo) two (L, R at 16, 20); byte +1.
public let levelSampleOffsets: [UInt8: [Int]] = [0x01: [17], 0x02: [17, 21]]   // stereo L/R order: HYPOTHESIS
// Level byte -> dBFS. CONFIRMED: -20 dB -> 171, 0 dB -> 255; linear between and below is HYPOTHESIS.
public let levelByteAnchors: ((byte: Int, db: Double), (byte: Int, db: Double)) = ((171, -20), (255, 0))
// 0x95 per-track level stream: [u32 len][u32 count] then count x [level u8][object u8][00 00]; bit 7 = clip.
public let levelStreamLead: UInt8 = 0x95
public let levelCountOffset = 8
public let levelEntriesOffset = 12
public let levelEntryLen = 4
public let levelClipFlag: UInt8 = 0x80       // CONFIRMED: drives the Clip LED correctly (hardware 2026-11-16)

// MARK: - Console session
public let maxMessageLen = 300               // largest data message PT ever sent (all captures); stay within it
public let meterSendIntervalS = 0.033        // at most ~30 meter frames/s per unit, only when changed
public let repaintAfterClaimS = 1.0          // repaint everything this long after a claim (displays may clear post-claim)
public let interfaceRetryS = 2.0             // reopen BPF this often while the console's Ethernet adapter is gone
public let reclaimBackoffS = 3.0             // min seconds between claim attempts on an unresponsive unit

// MARK: - EUCON surface emulation (docs/protocol-eucon.md)
public let euconService = "_EuConProxy._tcp"  // advertised by the surface (E1)
public let euconVersionTXT = "2026.4.0"       // TXT "version" the iPad advertised
public let euconPort: UInt16 = 50777          // our listening port (the iPad used an ephemeral one)
public let initDelayS = 0.15                  // the iPad sent its init ~150 ms after its reply (E2)
public let euconHeartbeat = Bytes(hex: "03000000")   // surface -> EuControl on the 2nd connection (E1)
public let euconHeartbeatS = 5.0
public let clientHelloLead: UInt8 = 0x0A
public let controlLead: UInt8 = 0x82          // [lead][flags 3B][u32 object][u32 param][i32 value]
public let textLead: UInt8 = 0x86             // [lead][3B][u32 object][u32 param][u32 len][u32 strlen][text]
public let labelLead: UInt8 = 0x8E, knobLead: UInt8 = 0x8D
public let counterLead: UInt8 = 0x80, counterKind: UInt8 = 0x14, appNameKind: UInt8 = 0x04
public let transportLead: UInt8 = 0x00, transportKind: UInt8 = 0x06
public let transportCommand: UInt8 = 0x00, transportState: UInt8 = 0x01
// Track list: 84 01 00 01 | u32 length | u32 count | u32 count | u32 count*4 | count x u32 object. CONFIRMED (P1, P2).
public let trackListLead: UInt8 = 0x84, trackListKind = Bytes(hex: "010001"), trackListHeader = 20
public let controlFlagsSurface = Bytes(hex: "000003")   // flags the iPad used on fader 0x82 (E3)
public let controlFlagsSubscribe = Bytes(hex: "7c0154") // most common iPad flags; first byte varies (meaning unknown)
public let controlFlagsActivate = Bytes(repeating: 0, count: 3)
public let paramTrackSubscribe: UInt32 = 2    // EuControl answers with that track's full state (iPad 15:04:21)
public let paramTrackActivate: UInt32 = 3     // enables that track's meters (bridge runs 39 vs 40)
public let paramTrackName: UInt32 = 8, paramFader: UInt32 = 9, paramFaderText: UInt32 = 11, paramFaderTouch: UInt32 = 12
public let paramTrackNumber: UInt32 = 30      // 0x86 text: track number (object ids are per connection)
// Soft keys (S1/S2): press 00 [bank] [key] 00 1/0; labels 80 [bank] [key] 00 … text@12; grid labels 8f 02 [key] 00
// [u32 page @4] text@28; light 00 [bank] [key] 07 [u32] inverted (0 = lit); grid page 00 02 1a 00 [page].
public let softkeyLead: UInt8 = 0x00, softkeySub: UInt8 = 0x00
public let softkeyBankCommands: UInt8 = 0x02, softkeyBankMemLoc: UInt8 = 0x03
public let softkeyLabelField: UInt8 = 0x00, softkeyLightSub: UInt8 = 0x07
public let gridLabelLead: UInt8 = 0x8F, gridPageKey: UInt8 = 0x1A
