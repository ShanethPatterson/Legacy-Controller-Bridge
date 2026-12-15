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
public let maxReceiveBytes = 65536             // per EUCON TCP read
public let ackTimeoutS = 0.25
public let ackPollS = ackTimeoutS / 5          // receive window while waiting for an ack
public let maxRetries = 4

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
public let peakHoldS = 4.0                    // a strip meter's peak bit stays this long (PT, S11)
public let faderMaxPosition = 1023           // D-Command fader travel (10 bits)
public let meterSlotLen = 16                 // [left bar][left peak][right bar][right peak], u32 BE each

// MARK: - Input records (unit -> host)
public let kindEncoder: UInt8 = 0x02         // [kind][5][a][b][0x40 + delta]
public let encoderBias = 0x40
public let encoderRecordLen = 5
public let switchRecordLen = 5
public let faderRecordLen = 6
public let faderTouchB: UInt8 = 0x00         // switch b=0x00 at a=strip is the fader touch sensor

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
public let containerRecordsAt = 8, grValueAt = 16   // first record in a 9a 01; a GR record's u32 value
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
public let levelStreamScale = 2              // 0x95 level x 2 = 9a 01 level byte (E6, dump80)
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
public let softkeyPageSelect = Bytes(hex: "0013a200")   // + u32 grid page (S2)
public let gridLabelTextLenAt = 24, softkeyLabelTextLenAt = 8   // u32 text length, text follows (0x8f, 0x80)

// MARK: - EUCON channel params (docs/protocol-eucon.md parameter table)
public let paramMute: UInt32 = 13, paramSolo: UInt32 = 14, paramRecEnable: UInt32 = 15
public let paramFocusTrack: UInt32 = 17       // set only on one selected track (focus/primary)
public let paramSelect: UInt32 = 18           // surface tap command AND per-track selection state
public let paramInputMonitor: UInt32 = 19, paramAutomation: UInt32 = 20
public let paramPan: UInt32 = 44, paramPanText: UInt32 = 45, paramPanTouch: UInt32 = 46
public let paramPanRight: UInt32 = 47, paramPanRightText: UInt32 = 48, paramPanRightTouch: UInt32 = 49   // I2
public let paramFolderOpen: UInt32 = 80       // folder track: 1 open / 0 closed; a surface tap toggles it (I2)
public let paramTrackColor: UInt32 = 27       // ARGB as a signed i32 (L1 2026-11-18, HYPOTHESIS)
public let paramTrackType: UInt32 = 50        // L1 2026-11-18, HYPOTHESIS strong: one track of each type
public let trackTypes: [String: Int] = ["audio": 1, "midi": 2, "instrument": 3, "master": 5, "aux": 6, "vca": 8, "folder": 13]
public let paramGroupColor: UInt32 = 29       // the track's group colour (L1 16:37, CONFIRMED with the user)
public let noGroupColor = Int(Int32(bitPattern: 0xFF6C6C6C))   // param 29 of a track in no group
public let paramFolderMember: UInt32 = 81     // every track: 1 top level, 2 in an open folder, 3 in a closed one
public let folderTopLevel: Int32 = 1           //   (2026-12-01 dump74 + I2); members run right after their folder
public let paramReset: UInt32 = 89            // reset the touched control to its default (E5: fader -> 750)
public let controlFlagsTap: [UInt32: Bytes] = [paramMute: Bytes(hex: "000001"), paramSolo: Bytes(hex: "000000"),
                                               paramSelect: Bytes(hex: "000003"), paramRecEnable: Bytes(hex: "000002"),
                                               paramInputMonitor: Bytes(hex: "000003")]   // flags the iPad used (E5, E11)
public let controlFlagsAutomation = Bytes(hex: "110110")   // E11
public let controlFlagsZero = Bytes(repeating: 0, count: 3)   // pan, reset, folder (E5, I2)
public let selectTapValue: Int32 = 0          // the iPad sent select with value 0: select only this track
public let selectAddValue: Int32 = 1, selectRangeValue: Int32 = 2   // add/remove (Cmd), extend range (Shift): live L1
public let autoOff = 0x00, autoRead = 0x01, autoTouch = 0x02, autoLatch = 0x04, autoWrite = 0x0C   // E11
public let autoTouchLatch = 0x08, autoTrimBit = 0x20
public let autoCycle = [autoRead, autoTouch, autoLatch, autoWrite, autoOff]   // the strip auto switch steps these
public let transportGoToStart: UInt8 = 0x05       // RTZ; one-shot, no state reply (iPad 2026-12-01)
public let transportRecord: UInt8 = 0x00         // armed: EuControl flashes its state 1/0 (iPad 2026-12-01)
public let transportPlay: UInt8 = 0x01, transportStop: UInt8 = 0x02, transportFF: UInt8 = 0x03
public let transportRewind: UInt8 = 0x04, transportLoop: UInt8 = 0x06   // 06 = Loop Playback (E11, P2)

// MARK: - D-Command strip switches/LEDs (same address; docs/protocol-dcommand.md)
public let switchMute: UInt8 = 0x45, switchSolo: UInt8 = 0x44, switchSelect: UInt8 = 0x43
public let switchRecEnable: UInt8 = 0x42, switchInputMonitor: UInt8 = 0x4E
public let switchAutoMode: UInt8 = 0x46, switchAutoTrim: UInt8 = 0x4C
public let switchSends: UInt8 = 0x22          // HYPOTHESIS: strip mode block, order 10/10
public let stripAutoLEDWrite: UInt8 = 0x47, stripAutoLEDTrim: UInt8 = 0x4A
public let autoModeLEDs: [Int: [UInt8]] = [autoRead: [0x4B], autoTouch: [0x48], autoLatch: [0x49],
                                           autoTouchLatch: [0x48, 0x49], autoWrite: [stripAutoLEDWrite]]
public let stripAutoLEDs: [UInt8] = [0x47, 0x48, 0x49, 0x4A, 0x4B]
public let stripKnobCell: [UInt8: UInt8] = [stripKnobUpper: 0x05, stripKnobLower: 0x06]   // pairing HYPOTHESIS
public let nameCell: UInt8 = 0x07             // bottom strip display (hardware-verified)
public let ledOff = 0, ledOn = 1

// MARK: - D-Command main-unit switches (LED at the same address)
public let consoleTransport: [Address: UInt8] = [Address(0x18, 0x06): transportPlay, Address(0x18, 0x05): transportStop,
                                                 Address(0x18, 0x1D): transportLoop,
                                                 Address(0x18, 0x07): transportRecord,
                                                 Address(0x18, 0x0E): transportGoToStart]
public let consoleTransportHold: [Address: UInt8] = [Address(0x18, 0x03): transportRewind, Address(0x18, 0x04): transportFF]
public let globalAutoModes: [Address: Int] = [Address(0x10, 0x3B): autoWrite, Address(0x10, 0x3D): autoTouch,
                                              Address(0x10, 0x3E): autoRead, Address(0x10, 0x3F): autoLatch,
                                              Address(0x10, 0x40): autoOff]
public let globalAutoTrim = Address(0x10, 0x3C)
public let globalLEDMirror: UInt8 = 0x11      // PT lit each global-section LED at 10/xx and 11/xx together
public let doToAll = Address(0x10, 0x20), doToSelected = Address(0x10, 0x1F)
public let escape = Address(0x10, 0x2C)          // HYPOTHESIS (strong): LED flashed after a PT error
public let sessionSave = Address(0x1E, 0x05)
public let setToDefault = Address(0x10, 0x21)    // HYPOTHESIS: switch map order 7/9 (manual p.46 panel)
public let modShift = Address(0x21, 0x00), modCtrl = Address(0x21, 0x01), modOption = Address(0x21, 0x02)
public let modCmd = Address(0x21, 0x03)
public let soloClear = Address(0x10, 0x2E)
public let bankLeft = Address(0x13, 0x04), bankRight = Address(0x13, 0x05)
public let nudgeLeft = Address(0x13, 0x00), nudgeRight = Address(0x13, 0x01)
public let softkeyPanel: UInt8 = 0x1F, sessionPanel: UInt8 = 0x1E, transportPanel: UInt8 = 0x18
public let consoleSoftkeys = 24               // 1f/00-1f/17
public let consoleFuncKeys: [UInt8] = Array(0x18...0x1D)   // the six Func soft keys
public let softkeyDisplayTop = (0..<6).map { Address(0x1F, 0x1E + UInt8($0)) }
public let softkeyDisplayBottom = (0..<6).map { Address(0x1F, 0x24 + UInt8($0)) }   // PT-driven capture 16:11-16:19
public let customFaderLEDs = (0x34...0x3A).map { Address(0x10, UInt8($0)) }
public let counterModeLED: [UInt8: Address] = [0x00: Address(0x14, 0x08), 0x01: Address(0x14, 0x05)]
public let counterShown: UInt8 = 0x00
public let appNamePlaceholders: Set<String> = ["Connected", ""]

// MARK: - Console units (Hardware): strips per model, the main unit's model, the default left-to-right order
public let unitStrips = ["D-CMD-F": 16, "D-CMD-M": 8]
public let mainUnitModels: Set<String> = ["D-CMD-M"]
public let defaultUnits = ["D-CMD-F", "D-CMD-M"]

// MARK: - Bridge timing
public let flashS = 0.15                      // Nudge/Bank LED blip on press
public let blinkHalfPeriodS = 0.4             // software blink for solo-implied mutes and Write
public let statusRefreshS = 1.0
public let readoutHoldS = 0.5                 // keep a value readout this long after release, then the name
public let explicitMuteWindowS = 1.0          // a mute change this soon after a console mute press counts as explicit
public let syncRefreshS = 1.0                 // full repaint of every strip from EuControl's state
public let doublePressS = 0.3, holdS = 0.6
public let renumberRepaintS = 0.2             // one repaint after a burst of track renumbers
public let folderOpenWaitS = 0.3              // opening a folder before a spill: wait for its members' numbers
public let frontAppPollS = 0.5
public let statusWaitingEucon = ["Bridge", "Ready", "", "Waitng", "for", "EuCon"]
public let statusNoTracks = ["EuCon", "Connct"]

// MARK: - EQ / DYN sections and EUCON's shared 8-knob page (0x8d / 0x8e)
public let eqKnobs: [String: [UInt8]] = ["LF": [0x24, 0x28, 0x29], "LMF": [0x2B, 0x2C, 0x2D],   // band -> (Q, freq, gain)
                                          "HMF": [0x33, 0x34, 0x35], "HF": [0x1A, 0x3B, 0x3C]]
public let eqBands = ["LF", "LMF", "HMF", "HF"]
public let eqInButtons: [String: UInt8] = ["LF": 0x2A, "LMF": 0x2E, "HMF": 0x36, "HF": 0x3D]
public let eqModeButtons: [String: UInt8] = ["LF": 0x25, "HF": 0x38]
public let sectionBypass: UInt8 = 0x05
public let dynKnobs: [String: UInt8] = ["knee": 0x1F, "ratio": 0x22, "attack": 0x25, "release": 0x26, "gain": 0x27,
                                        "threshold": 0x2A]   // roles matched against EuControl knob labels
public let knobCtx = Bytes(hex: "f88d98")     // the iPad's knob-page handle, fixed across sessions
public let knobKindTouch: UInt8 = 0x00, knobKindPush: UInt8 = 0x01, knobKindValue: UInt8 = 0x02
public let knobKindSelect: UInt8 = 0x08, knobKindIn: UInt8 = 0x09, knobKindPosition: UInt8 = 0x64
public let knobKindEnterChannel: UInt8 = 0x0B, enterChannelGroup: UInt8 = 0x04, enterChannelValue: Int32 = 0x82
public let knobGroup: UInt8 = 0x00, pageGroup: UInt8 = 0x01, titleGroup: UInt8 = 0x06
public let focusWaitS = 0.3                    // a select tap until EuControl has moved its focus
public let pageMix: UInt8 = 7                  // with a VCA focused: the tracks it controls, by name (L1 16:42)
public let channelPages: [String: UInt8] = ["inserts": 0, "input": 1, "dynamics": 2, "eq": 3, "sends": 4, "pan": 5,
                                            "group": 6, "mix": 7]   // EuControl's knob-page list (protocol-eucon.md)
public let encoderSelUpper: UInt8 = 0x12, encoderBMPUpper: UInt8 = 0x18   // the upper encoder's two switches
public let pageInserts: UInt8 = 0, pageEQ: UInt8 = 3, pageDynamics: UInt8 = 2, pageSends: UInt8 = 4
public let knobKindParamPage: UInt8 = 0x06, knobKindBack: UInt8 = 0x03   // inside an open plug-in (I1)
public let knobKindConfig: UInt8 = 0x07       // config mode on/off: insert / send browser (I1 11:30:33–48, S2)
public let knobKindSlotUsed: UInt8 = 0x6E                                 // per knob: 1 = has a parameter (I1)
public let sectionPageSwitch: [UInt8: UInt8] = [0x1A: 0x43, 0x1B: 0x1E]    // EQ / DYN Page (switch map, HYPOTHESIS strong)
public let sectionCycleSwitch: UInt8 = 0x02     // EQ / DYN Cycle (1b/02 test mode CONFIRMED; 1a/02 HYPOTHESIS strong)
public let minMappedRoles = 2                  // a plug-in map with fewer knobs is not offered by Cycle
public let maxParamPages = 64                 // stop paging here if page 0 never comes back (EQuilibrium has more than 16)
public let labelSubName: UInt8 = 0x67, labelSubValue: UInt8 = 0x66
public let knobMax = 999, knobSlots = 8, panCenter = 500
public let ringCCWBit = 31, ringLEDs = 15     // bits 31 (CCW) down to 17 (CW); bit 24 = center
public let encoderStep = 6                    // EuControl knob units per encoder count at slow speed
public let encoderAccel = true                // scale by |delta| too: fast spins already report bigger deltas
public let labelWaitS = 0.15                  // time for EuControl to relabel after a page change (E9)
