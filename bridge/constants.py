"""Bridge constants. Protocol facts cite docs/protocol-dcommand.md."""

# --- Network ---
INTERFACE = "en11"                     # the Pro Tools Mac's access-port interface to the console switch
BROADCAST_MAC = b"\xff" * 6
ETHERTYPE_DCMD = 0x885F

# --- BPF (macOS <net/bpf.h>; _IOW/_IOR encodings for 64-bit) ---
BIOCSETIF = 0x8020426C                 # _IOW('B', 108, struct ifreq)  (ifreq = 32 bytes)
BIOCIMMEDIATE = 0x80044270             # _IOW('B', 112, u_int)
BIOCSHDRCMPLT = 0x80044275             # _IOW('B', 117, u_int): we supply the source MAC
BIOCSSEESENT = 0x80044277              # _IOW('B', 119, u_int): don't loop our own frames back
BIOCGBLEN = 0x40044266                 # _IOR('B', 102, u_int)
BPF_DEVICE_COUNT = 256
BPF_ALIGNMENT = 4                      # BPF_WORDALIGN on macOS
IFREQ_SIZE = 32

# --- D-Command framing ---
HEADER_FORMAT = "!HHIIHBB"             # len, checksum, seq, ack, reserved, type, count
HEADER_LEN = 16
TYPE_DATA = 0x00
TYPE_METER = 0x02
TYPE_ACK = 0xA0
TYPE_DISCOVER = 0xB0
TYPE_ANNOUNCE_UNCLAIMED = 0xE0
TYPE_ANNOUNCE_CLAIMED = 0xE1
TYPE_CLAIM = 0xE2
TYPE_RELEASE = 0xE3
ANNOUNCE_NAME_OFFSET = 24              # body offset of the NUL-terminated unit name
FIRST_DATA_SEQ = 2                     # claim uses seq 1; data starts at 2 (S3)

# --- Session timing ---
KEEPALIVE_INTERVAL_S = 30.0            # host sends an empty data message per unit (S4)
ACK_TIMEOUT_S = 0.25
MAX_RETRIES = 4
DISCOVERY_TIMEOUT_S = 12.0             # unit announces every 5–9 s

# --- Records (kind, len) ---
KIND_SWITCH = 0x00                     # LED out / switch+touch in; [kind][5][a][b][0|1]
KIND_FADER_POS = 0x01                  # unit->host position, 10-bit = hi << 2 | lo
KIND_FADER_MOTOR = 0x03                # host->unit motor target
KIND_RING = 0x04                       # u32 one-hot LED ring
KIND_TEXT = 0x05                       # [flag][6 chars]
KIND_SEGMENTS = 0x02                   # 7-segment display: [dot mask][8 glyphs, rightmost digit first]
# Main-unit counter (S2 + meter captures: PT counting 0:00.121, .149, .182 ... rightmost digit first). Dot mask bits
# count from the LEFT display position, the dot drawn right of that digit: PT's 0x14 = "0.00.121". CONFIRMED (PT's
# writes; webcam 15:53, bits counted from the right put the dots one place off).
COUNTER_ADDR = (0x14, 0x00)
COUNTER_DIGITS = 8
SEVEN_SEGMENT = {"0": 0x7E, "1": 0x30, "2": 0x6D, "3": 0x79, "4": 0x33, "5": 0x5B, "6": 0x5F, "7": 0x70,
                 "8": 0x7F, "9": 0x7B, "-": 0x01}   # abcdefg = bits 6..0; "-" (segment g) is HYPOTHESIS
COUNTER_SEPARATORS = ":.|"
# EuControl counter strings: 80 14 [which] 00 [u32 len] [u32 strlen] [text]; 00 = "38| 2| 262" (bars|beats),
# 01 = "1:06.313" (min:sec), bridge dump 34. Which one is PT's main counter is HYPOTHESIS.
COUNTER_LEAD, COUNTER_KIND = 0x80, 0x14
COUNTER_SHOWN = 0x00
# Focused EUCON application: EuControl sends 80 04 00 00 [len][strlen][text] = "Connected", then the app's name
# ("Pro Tools 26Mac") when it takes focus (bridge dumps 2026-11-16); logged only. The soft key display's top row shows
# the frontmost macOS application instead (any app; bridge/frontapp.py), polled every FRONT_APP_POLL_S.
FRONT_APP_POLL_S = 0.5
APP_NAME_KIND = 0x04
APP_NAME_PLACEHOLDERS = ("Connected", "")
# Soft key display (main unit): 6 columns x 2 rows of 6-char cells; PT wrote "Pro"/"Tools", "Has"/"a", "Dialog"... down
# the columns (PT-driven capture 16:11-16:19). Top row 1f/1e-23, bottom row 1f/24-29.
SOFTKEY_DISPLAY_TOP = tuple((0x1F, 0x1E + col) for col in range(6))
SOFTKEY_DISPLAY_BOTTOM = tuple((0x1F, 0x24 + col) for col in range(6))
# Counter mode LEDs left of the display, top to bottom: 14/05 H:M:S:MS, 14/06 H:M:S:F, 14/07 Feet:Frms, 14/08 Bars:Beats.
# 14/08 lit Bars:Beats alone (webcam 15:59); the other three step down in order but each photo also showed the LED
# below lit, so their exact mapping is HYPOTHESIS.
COUNTER_MODE_LED = {0x00: (0x14, 0x08), 0x01: (0x14, 0x05)}   # EuControl counter -> mode LED

TEXT_CELL_CHARS = 6
TEXT_FLAG_ON = 0x01
STRIP_TEXT_CELLS = (0x05, 0x06, 0x07)   # top, middle, bottom strip displays (hardware-verified)

# --- Meters (type 0x02 to a 16-strip unit) ---
METER_HEADER = bytes.fromhex("06047d00")   # constant in every capture; meaning unknown
METER_STRIPS = 16
METER_SLOT_LEN = 16                    # [left bar][left peak][right bar][right peak], u32 BE each
METER_COLUMN_LEDS = 32                 # bit 0 = bottom (-60), bit 31 = Clip (hardware-verified)

# --- Input records (unit -> host) ---
KIND_ENCODER = 0x02                    # [kind][5][a][b][0x40 + delta]
ENCODER_BIAS = 0x40
ENCODER_RECORD_LEN = 5
SWITCH_RECORD_LEN = 5
FADER_RECORD_LEN = 6
FADER_TOUCH_B = 0x00                   # switch b=0x00 at a=strip is the fader touch sensor
RING_CCW_BIT = 31                      # fully counter-clockwise LED; PT only ever lit bits 17..31
RING_LEDS = 15                         # bits 31 (CCW) down to 17 (CW); bit 24 = center (pan center)
ENCODER_COUNTS_PER_LED = 4             # encoder counts per ring step; 1 felt far too fast on hardware
FADER_MAX = 1023

# --- Touch-sensitive knob addresses (touch arrives as a switch at the knob's own address) ---
STRIP_KNOB_ROWS = (0x0C, 0x0D)         # addr_b of the two strip knob rows (echo test 12:10–12:15)
STRIP_KNOB_UPPER, STRIP_KNOB_LOWER = STRIP_KNOB_ROWS
STRIP_KNOB_CELL = {STRIP_KNOB_UPPER: 0x05, STRIP_KNOB_LOWER: 0x06}   # knob's 6-char display; pairing is HYPOTHESIS
# Pan (E5, docs/protocol-eucon.md): surface touch 46 + target 44 (flags 000000); EuControl position 44/47, text 45/48.
PARAM_PAN, PARAM_PAN_TEXT, PARAM_PAN_TOUCH = 44, 45, 46
PARAM_PAN_RIGHT, PARAM_PAN_RIGHT_TEXT = 47, 48   # stereo right pan, as reported by EuControl (dump 34)
PARAM_PAN_RIGHT_TOUCH = 49             # surface: right-pan touch around a 47 gesture (iPad, I2 11:36:51-11:37:09)
CONTROL_FLAGS_PAN = bytes(3)
PAN_CENTER = 500
SECTION_KNOBS = {                      # addr_a -> addr_b set, from PT ring writes in S2
    0x1A: {0x1A, 0x24, 0x28, 0x29, 0x2B, 0x2C, 0x2D, 0x33, 0x34, 0x35, 0x3B, 0x3C},   # EQ
    0x1B: {0x1F, 0x22, 0x25, 0x26, 0x27, 0x2A},                                         # Dynamics
}

# --- Batching ---
MAX_MESSAGE_LEN = 300                  # largest data message PT ever sent (all captures); stay within it

# --- EUCON surface emulation (bridge/eucon) — docs/protocol-eucon.md ---
EUCON_SERVICE = "_EuConProxy._tcp"     # advertised by the surface (E1)
EUCON_VERSION_TXT = "2026.4.0"         # TXT "version" the iPad advertised
EUCON_PORT = 50777                     # our listening port (the iPad used an ephemeral one)
BRIDGE_LMAC = bytes.fromhex("0244434d4401")   # locally administered surface ID for the bridge
IPAD_LMAC = bytes.fromhex("673399cce6f3")     # iPad surface ID seen in TXT lmac and the 0x0b reply (E1, E2)
SURFACE_NAME_PREFIX = "Avid Control-"  # descriptor/instance names are prefix + last 2 ID bytes in hex (E1)
GREETING_LEN = 8
INIT_WINDOW_S = 1.0                    # surface messages within this window after its reply = init burst
INIT_DELAY_S = 0.15                    # the iPad sent its init ~150 ms after its reply (E2)
EUCON_HEARTBEAT = bytes.fromhex("03000000")   # surface -> EuControl on the 2nd connection (E1)
EUCON_HEARTBEAT_S = 5.0
CONTROL_FLAGS_SURFACE = bytes.fromhex("000003")   # flags the iPad used on fader 0x82 (E3)
PARAM_FADER = 9
PARAM_FADER_TOUCH = 12
PARAM_TRACK_NUMBER = 30                # 0x86 text: track number of an object (object ids are per connection)
PARAM_FOLDER_OPEN = 80                 # folder track: 1 open / 0 closed; a surface tap toggles it (I2)
PARAM_FOLDER_MEMBER = 81               # only folder members carry it (2 open, 3 closed; I2). HYPOTHESIS: members of one
                                       # folder are the run of tracks right after it that carry it
TEXT_LEAD = 0x86
# Track list: 84 01 00 01 | u32 length | u32 count | u32 count | u32 count*4 | count x u32 object id. CONFIRMED: sent
# whenever the set of tracks changes; a deleted or inactive track's object leaves it, a re-activated track comes back
# under a new id (captures/ipadctl__pt_probe1__new_delete_track_2026-11-18.pcap, ..._probe2__tracks_save_transport_...).
TRACK_LIST_LEAD, TRACK_LIST_KIND, TRACK_LIST_HEADER = 0x84, bytes.fromhex("010001"), 20
TRACK_MAP_TIMEOUT_S = 15.0

# --- Fader taper: (dB, D-Command position, EUCON value). PT's own readouts on each protocol, isotonic fit of
#     S7 (D-Command motor+text) and E-series/bridge dumps (EUCON param 9 + param 11 text). 0 dB on the
#     D-Command is 772 (S6: PT's default for new tracks); the fit gave 767. ---
TAPER_ANCHORS = (
    (None, 0, 0),                      # -inf
    (-60, 84, 70), (-40, 144, 135), (-30, 196, 256), (-20, 301, 380), (-15, 399, 441),
    (-10, 522, 524), (-6, 622, 614), (-3, 697, 682), (0, 772, 750), (3, 836, 818),
    (6, 901, 886), (9, 962, 955), (12, 1023, 1023),
)

# --- Console units (bridge/hardware.py): strips per model, the main unit's model, the default left-to-right order ---
UNIT_STRIPS = {"D-CMD-F": 16, "D-CMD-M": 8}
MAIN_UNIT_MODELS = {"D-CMD-M"}
DEFAULT_UNITS = ("D-CMD-F", "D-CMD-M")
# Bank/Nudge switches on M (survey 2026-11-16 13:49:45, three presses each): bank by all strips, nudge by one.
BANK_LEFT, BANK_RIGHT, NUDGE_LEFT, NUDGE_RIGHT = (0x13, 0x04), (0x13, 0x05), (0x13, 0x00), (0x13, 0x01)

# --- EUCON channel params (docs/protocol-eucon.md parameter table) ---
PARAM_TRACK_NAME = 8                   # 0x86 text (29-track iPad session: obj 27 = "Click 1.cm")
PARAM_FADER_TEXT = 11                  # 0x86 fader readout per track, e.g. obj 27 = "-12.8 dB" (bridge dump 13:40)
# Surface -> EuControl, one per track object as EuControl announces track numbers; EuControl answers with
# that track's full state (names, fader, mutes, meters). CONFIRMED (iPad, 2026-11-16 15:04:21: 58 sends for
# objects 54-82, snapshot began 1 ms later). Replaying recorded ones targets stale object ids after PT restarts.
PARAM_TRACK_SUBSCRIBE = 2
CONTROL_FLAGS_SUBSCRIBE = bytes.fromhex("7c0154")   # most common iPad flags; first byte varies (meaning unknown)
# Sent by the iPad (value 1, flags 000000) to every track object ~120 ms after subscribing. Enables that track's
# meters. CONFIRMED (bridge runs 39 vs 40: 2 of 29 tracks metered without it, all 29 with it).
PARAM_TRACK_ACTIVATE = 3
CONTROL_FLAGS_ACTIVATE = bytes(3)
SESSION_OBJECT_PARAMS = {PARAM_TRACK_SUBSCRIBE, PARAM_TRACK_ACTIVATE}   # name live object ids: never replay
PARAM_MUTE = 13                        # surface: tap = value 1; EuControl: state 1/0
PARAM_SOLO = 14
PARAM_SELECT = 18                      # surface tap command AND EuControl's per-track selection state (1/0)
PARAM_FOCUS_TRACK = 17                 # set only on one selected track (focus/primary); not the selection set
PARAM_TRACK_COLOR = 27                 # packed colour (negative i32), observed per track
PARAM_REC_ENABLE = 15                  # tap; EuControl state toggles 0/1 ~0.26 s while armed (it does the flash)
PARAM_INPUT_MONITOR = 19               # tap; state 1/0 (E11)
PARAM_AUTOMATION = 20                  # mode value, see AUTO_* (E11)
CONTROL_FLAGS_TAP = {PARAM_MUTE: bytes.fromhex("000001"), PARAM_SOLO: bytes.fromhex("000000"),
                     PARAM_SELECT: bytes.fromhex("000003"), PARAM_REC_ENABLE: bytes.fromhex("000002"),
                     PARAM_INPUT_MONITOR: bytes.fromhex("000003")}   # flags the iPad used (E5, E11)
CONTROL_FLAGS_AUTOMATION = bytes.fromhex("110110")                  # E11
CONTROL_FLAGS_FOLDER = bytes(3)                                     # iPad folder icon: 82 000000 [obj] 50 1 (I2)
AUTO_OFF, AUTO_READ, AUTO_TOUCH, AUTO_LATCH, AUTO_WRITE = 0x00, 0x01, 0x02, 0x04, 0x0C   # E11; Write by order only
AUTO_TOUCH_LATCH = 0x08
AUTO_TRIM_BIT = 0x20
AUTO_CYCLE = (AUTO_READ, AUTO_TOUCH, AUTO_LATCH, AUTO_WRITE, AUTO_OFF)   # strip auto switch steps through these

# Transport: surface command `00 06 [button] 00 00000001`; EuControl state `00 06 [button] 01 [0/1]` (E11)
TRANSPORT_LEAD, TRANSPORT_KIND = 0x00, 0x06
TRANSPORT_COMMAND, TRANSPORT_STATE = 0x00, 0x01
TRANSPORT_PLAY, TRANSPORT_STOP = 0x01, 0x02          # CONFIRMED (E11 15:09:13 / 15:09:17)
TRANSPORT_FF, TRANSPORT_REWIND = 0x03, 0x04          # hold: value 1 on press, 0 on release (iPad 16:35:34 / 16:35:49)
# EuControl soft keys (iPad, captures/ipadctl__softkeys__save_loop_memloc_2026-11-16.pcap): press 00 [bank] [key] 00 1,
# release ... 0. Bank 02 = the user's command soft keys (24 keys: Save = 01, Loop Play 0e, Loop Record 0f), bank 03 =
# Memory Locations (keys 00-04 = 1-5). Key = position on the EuControl soft key page. CONFIRMED (21:04:15-21:05:28).
SOFTKEY_LEAD, SOFTKEY_SUB = 0x00, 0x00
SOFTKEY_BANK_COMMANDS, SOFTKEY_BANK_MEMLOC = 0x02, 0x03
# Soft key labels and lights (docs/protocol-eucon.md S1/S2): 80 [bank] [key] 00 … text; grid labels 8f 02 [key] 00 …
# [u32 page @4] text @28; light 00 [bank] [key] 07 [u32] inverted (0 = lit); grid page 00 02 1a 00 [page].
SOFTKEY_BANKS = (SOFTKEY_BANK_COMMANDS, SOFTKEY_BANK_MEMLOC)
SOFTKEY_LABEL_FIELD, SOFTKEY_LIGHT_SUB = 0x00, 0x07
GRID_LABEL_LEAD, GRID_PAGE_KEY = 0x8F, 0x1A
CONSOLE_SOFTKEYS = 24                  # 1f/00-1f/17 (labelled Management/Edit/Mem-MIDI/Prefs/Automation categories)
CONSOLE_FUNC_KEYS = range(0x18, 0x1E)  # 1f/18-1f/1d, the six Func soft keys
SOFTKEY_PANEL = 0x1F
TRANSPORT_LOOP = 0x06                 # Loop Playback: iPad loop button (E11) and Options > Loop Playback state (P2)
SELECT_TAP_VALUE = {PARAM_SELECT: 0}                              # iPad sent select with value 0
# Surface messages that are user actions, stripped from replayed captures (fader, touch, mute, solo,
# select, pan, pan touch, reset) and 0x8d knob kinds (touch, push, value, select, in).
USER_ACTION_PARAMS = {9, 12, 13, 14, 15, 18, 19, 20, 44, 46, 89}
USER_ACTION_KNOB_KINDS = {0x00, 0x01, 0x02, 0x08, 0x09}
SURFACE_GOODBYE = bytes.fromhex("23000000")   # surface -> EuControl when the app closes (bisected, Phase 4)

# --- D-Command strip switches/LEDs (same address; docs/protocol-dcommand.md) ---
SWITCH_MUTE = 0x45                     # CONFIRMED (S8)
SWITCH_SOLO = 0x44                     # HYPOTHESIS: yellow switch (echo test photo)
SWITCH_SELECT = 0x43                   # CONFIRMED (S8)
SWITCH_REC_ENABLE = 0x42               # survey 2026-11-16 15:35:23 (strip 1)
SWITCH_INPUT_MONITOR = 0x4E            # survey 15:35:20
SWITCH_AUTO_MODE = 0x46                # survey 15:35:02 (cycles the strip's mode)
SWITCH_AUTO_TRIM = 0x4C                # survey 15:35:15
SWITCH_SENDS = 0x22                    # HYPOTHESIS: strip mode block, order 10/10 (docs/dcommand-switch-map.md)
# Strip automation LEDs (PT-driven capture 16:16-16:17): WR 47, TC 48, LT 49, TM 4a, RD 4b; Touch/Latch = TC + LT.
STRIP_AUTO_LED_WRITE, STRIP_AUTO_LED_TRIM = 0x47, 0x4A
AUTO_MODE_LEDS = {AUTO_READ: (0x4B,), AUTO_TOUCH: (0x48,), AUTO_LATCH: (0x49,), AUTO_TOUCH_LATCH: (0x48, 0x49),
                  AUTO_WRITE: (STRIP_AUTO_LED_WRITE,)}
STRIP_AUTO_LEDS = (0x47, 0x48, 0x49, 0x4A, 0x4B)

# --- D-Command main-unit switches (survey 2026-11-16 15:33-15:34; LED at the same address) ---
CONSOLE_TRANSPORT = {(0x18, 0x06): TRANSPORT_PLAY, (0x18, 0x05): TRANSPORT_STOP, (0x18, 0x1D): TRANSPORT_LOOP}   # 1d = Loop Playback (test mode)
CONSOLE_TRANSPORT_HOLD = {(0x18, 0x03): TRANSPORT_REWIND, (0x18, 0x04): TRANSPORT_FF}
GLOBAL_AUTO_MODES = {(0x10, 0x3B): AUTO_WRITE, (0x10, 0x3D): AUTO_TOUCH, (0x10, 0x3E): AUTO_READ,
                     (0x10, 0x3F): AUTO_LATCH, (0x10, 0x40): AUTO_OFF}
GLOBAL_AUTO_TRIM = (0x10, 0x3C)
GLOBAL_LED_MIRROR = 0x11               # PT lit each global-section LED at 10/xx and 11/xx together (16:16-16:18)
FLASH_S = 0.15                         # Nudge/Bank LED blip on press (PT flashed them briefly)
DO_TO_ALL = (0x10, 0x20)               # held: the next strip/automation action applies to every track
DO_TO_SELECTED = (0x10, 0x1F)          # held: ... to the selected tracks
# Modifiers (sweep 16:10:25, narrated "shift control option alt"; docs/dcommand-switch-map.md). Pro Tools convention:
# Option = all tracks, Option+Shift = selected tracks; Option + fader touch = reset to 0 dB.
MOD_SHIFT, MOD_CTRL, MOD_OPTION, MOD_CMD = (0x21, 0x00), (0x21, 0x01), (0x21, 0x02), (0x21, 0x03)
HELD_SWITCHES = (DO_TO_ALL, DO_TO_SELECTED, MOD_SHIFT, MOD_CTRL, MOD_OPTION, MOD_CMD)
PARAM_RESET = 89                       # reset the touched control to its default (E5: fader -> 750); value 0
CONTROL_FLAGS_RESET = bytes(3)
SOLO_CLEAR = (0x10, 0x2E)
NAME_CELL = 0x07                       # bottom strip display (hardware-verified)
INTERFACE_RETRY_S = 2.0                # reopen BPF this often while the console's Ethernet adapter is gone
RECLAIM_BACKOFF_S = 3.0                # min seconds between claim attempts on an unresponsive unit
LED_OFF, LED_ON = 0, 1                 # LED record value. Value 2 (PT wrote it in S2) shows SOLID on hardware, not flashing
BLINK_HALF_PERIOD_S = 0.4              # software blink for solo-implied mutes; 0.25 felt too fast to the user
# Status shown across the first name cells while there is no track data (6 chars per strip).
STATUS_WAITING_EUCON = ("Bridge", "Ready", "", "Waitng", "for", "EuCon")
STATUS_NO_TRACKS = ("EuCon", "Connct")          # EuControl connected, no EUCON app in front (its own "Connected")
# While there is no track data, light every Custom Faders switch (Groups, Map, Tracks, Lock, Plug-In, Win, Bank/Cycle),
# as Pro Tools does when it is not in front (user, 2026-11-17). Addresses: switch map; LED = switch address CONFIRMED.
CUSTOM_FADER_LEDS = tuple((0x10, b) for b in range(0x34, 0x3B))
IDLE_LEDS = CUSTOM_FADER_LEDS
STATUS_REFRESH_S = 1.0
READOUT_HOLD_S = 0.5                   # keep a value readout this long after release, then the name
EXPLICIT_MUTE_WINDOW_S = 1.0           # a mute change this soon after a console mute press counts as explicit
SYNC_REFRESH_S = 1.0                  # full repaint of every strip from EuControl's state (bridge/strips.py)
DOUBLE_PRESS_S = 0.3                  # second press within this = double press (switches that map one)
HOLD_S = 0.6                          # held this long = press and hold (switches that map one)
RENUMBER_REPAINT_S = 0.2              # one repaint after a burst of track renumbers (a track inserted or moved in PT)
FOLDER_OPEN_WAIT_S = 0.3              # opening a folder before a spill: wait for its members' track numbers
REPAINT_AFTER_CLAIM_S = 1.0            # repaint everything this long after a claim (displays may clear post-claim)

# --- D-Command EQ section (D-CMD-M, addr_a 0x1A; live survey 13:09–13:12, docs/protocol-dcommand.md) ---
EQ_SECTION = 0x1A
EQ_KNOBS = {   # band -> (Q, freq, gain) addr_b
    "LF": (0x24, 0x28, 0x29), "LMF": (0x2B, 0x2C, 0x2D), "HMF": (0x33, 0x34, 0x35), "HF": (0x1A, 0x3B, 0x3C),
}
EQ_IN_BUTTONS = {"LF": 0x2A, "LMF": 0x2E, "HMF": 0x36, "HF": 0x3D}
EQ_MODE_BUTTONS = {"LF": 0x25, "HF": 0x38}
SECTION_BYPASS = 0x05                  # Bypass switch in both EQ and DYN (survey 2026-11-16 15:46:02 / 15:46:06)

# --- D-Command DYN section (D-CMD-M, addr_a 0x1B; live survey 13:13–13:14) ---
DYN_SECTION = 0x1B
DYN_KNOBS = {   # role -> addr_b; roles are matched against EuControl knob labels
    "knee": 0x1F, "ratio": 0x22, "attack": 0x25, "release": 0x26, "gain": 0x27, "threshold": 0x2A,
}

# --- EUCON plug-in page knobs (0x8d; docs/protocol-eucon.md "Plugin / EQ page knobs") ---
KNOB_LEAD = 0x8D
KNOB_CTX = bytes.fromhex("f88d98")     # iPad's knob-page handle; fixed across sessions, registered by the replayed setup
KNOB_KIND_TOUCH, KNOB_KIND_PUSH, KNOB_KIND_VALUE = 0x00, 0x01, 0x02
KNOB_KIND_SELECT, KNOB_KIND_IN = 0x08, 0x09
KNOB_KIND_POSITION = 0x64              # EuControl -> surface: knob position 0..999
KNOB_KIND_ENTER_CHANNEL = 0x0B         # iPad sent 8d 0b 04 00 01 <ctx> .. 82 before its first page change (E9)
ENTER_CHANNEL_GROUP, ENTER_CHANNEL_VALUE = 0x04, 0x82
KNOB_GROUP, PAGE_GROUP = 0x00, 0x01
PAGE_EQ, PAGE_DYNAMICS, PAGE_SENDS = 3, 2, 4   # page-button indices (labels from 8e 67 01 N, E9)
# Send level knob 0..999 against the EUCON fader scale: -inf = 0, 0 dB = 751 (E10: a send at 0 dB reads 751), top =
# 999. Between those, HYPOTHESIS: the send follows the fader's dB law (verify by ear/readout on the console).
SEND_KNOB_ANCHORS = ((0, 0), (750, 751), (1023, 999))
TITLE_GROUP = 0x06                     # 8e 67 06 N = title for page N, e.g. the plug-in name on EQ/Dynamics (E7, E9)
KNOB_MAX = 999
KNOB_SLOTS = 8
LABEL_LEAD = 0x8E
LABEL_SUB_NAME, LABEL_SUB_VALUE = 0x67, 0x66
ENCODER_STEP = 6                       # EuControl knob units per encoder count at slow speed (4 too slow, 10 a bit fast)
ENCODER_ACCEL = True                   # scale by |delta| too: the encoder already reports bigger deltas when spun fast

# --- Meters (EUCON 0x9a/01 containers -> D-Command meter frames) ---
METER_CONTAINER_LEAD, METER_CONTAINER_SUB = 0x9A, 0x01
METER_RECORD_LEN = {0x01: 20, 0x02: 24, 0x03: 28}   # 10 01 mono, 10 02 wider (stereo?), 10 03 gain reduction
METER_RECORD_LEAD = 0x10
GR_OBJECT_BASE = 0x1000_0000           # 10 03 record object = base + channel object
GR_UNITY = 255                         # 10 03 value at 0 dB reduction (E8)
GR_UNITS_PER_DB = 5.15                 # E8: ~152 at -20 dB GR; HYPOTHESIS beyond the two measured points
# EQ / DYN section meters (PT-driven capture 16:11-16:14 + panel photos). Records, not meter frames:
#   0a 06 1a 7d [b][b]  EQ Output        0b 08 1b 7d [u32]  DYN: top byte Gain Reduction, low byte Output
SECTION_METER_ADDR = 0x7D
KIND_EQ_METER, KIND_DYN_METER = 0x0A, 0x0B
SECTION_OUTPUT_SCALE_DB = (-42.0, -30.0, -18.0, -12.0, -6.0, -3.0, -1.0, 0.0)   # bit 0 upward (panel labels)
SECTION_GR_SCALE_DB = (0.0, 1.0, 2.0, 3.0, 5.0, 7.0, 10.0, 20.0)   # bit 31 downward (C/Lim labels); "0" lit while active
SECTION_GR_SHIFT = 24
METER_SILENCE_CENTI_DB = -14400
# dB -> lit segments, from steady-tone tests on the console (-40->3, -20->10, -16->13, -6->23) plus the
# 0 dBFS lights every segment below Clip (user: the top two amber LEDs must light at 0 dB). -60 is approximate.
METER_SEGMENT_ANCHORS = ((-60.0, 1), (-40.0, 3), (-20.0, 10), (-16.0, 13), (-6.0, 23), (0.0, 31))
METER_CLIP_BIT = 31
GR_TOP_BIT = 30                        # gain reduction lights downward from just below Clip
# Colour zones (manual p.7 meter drawing: green up to -6 dB, yellow from -6 dB to just below Clip; -6 dB lights 23
# segments in the tone tests): bits 0-22 green, 23-30 yellow. "compact" range keeps level/GR inside one zone.
METER_GREEN_SEGMENTS, METER_YELLOW_SEGMENTS = 23, 8
# 9a 01 level samples: 10 01 (mono) has one 4-byte field at record offset 16, 10 02 (stereo) two (L, R at 16, 20).
# Field = [00][level u8][? u8][? u8]; the level byte = 2 x the 0x95 byte + 1 and arrives ~8x as often.
LEVEL_SAMPLE_OFFSETS = {0x01: (17,), 0x02: (17, 21)}   # stereo L/R order: HYPOTHESIS
# Level byte -> dBFS. CONFIRMED (sig gen on ch1, bridge dump 13:39): -20 dB -> 171, 0 dB -> 255.
# Linear between and below the two points is HYPOTHESIS (4.2 bytes/dB).
LEVEL_BYTE_ANCHORS = ((171, -20.0), (255, 0.0))
# 0x95 = per-track level stream: [u32 len][u32 count] then count x [level u8][object u8][00 00]; level = low
# 7 bits (85 = -20 dB, 127 = 0 dB), bit 7 = clip. Used only for the clip flag; 9a samples are finer and faster.
LEVEL_STREAM_LEAD = 0x95
LEVEL_COUNT_OFFSET = 8
LEVEL_ENTRIES_OFFSET = 12
LEVEL_ENTRY_LEN = 4
LEVEL_CLIP_FLAG = 0x80                 # CONFIRMED: drives the Clip LED correctly (user, hardware 2026-11-16)
METER_SEND_INTERVAL_S = 0.033          # at most ~30 meter frames/s per unit, only when changed
