# D-Command protocol notes

Status tags:
- **CONFIRMED**: observed in a capture (cited) *and* mechanically verified across every frame in it.
  Structural facts (lengths, checksums, framing) can be CONFIRMED from an unlabeled capture
  because they're checked algorithmically. Facts about what a field *means* in terms of
  a user action require a labeled capture.
- **HYPOTHESIS**: consistent with the data but not proven. Each one lists the capture that would resolve it.

## Sources

| ID | File | Label status |
|----|------|--------------|
| S1 | `captures/dcmd__unlabeled__site-capture-1.pcap` (orig. `site-capture-1.pcap`) | **Unlabeled.** 59.3 s, 475 frames, VLAN 10 SPAN. Action unknown; see capture-requests R0. |
| S2 | `captures/dcmd__new_session_12trk_plugin_eqcomp__multi_action.pcap` (orig. `…_IF-1-2-3.pcap`) | **Labeled, multi-action.** 116 s, 2173 frames. According to you: open a new PTX, create 12 tracks, assign a plugin, use the dedicated EQ/COMP controls. Because it holds several actions, an individual event can only be tied to an action by inference. |
| S4 | `captures/dcmd__idle_session__no_touch_60s.pcap` | **Labeled (R2)**, live. Session open, transport stopped, no touch, 65 s. |
| S5 | `captures/dcmd__fader1_touch_move_release__slow_full_travel__no_track.pcap` | **Labeled**, live. Fader 1 moved with no track assigned (partial travel). |
| S6 | `captures/dcmd__create_24track_session__faders_unity.pcap` | **Labeled**, live. New 24-track session; all faders sent to 0 dB. |
| S7 | `captures/dcmd__fader1_touch_move_release__slow_full_travel.pcap` | **Labeled (R3)**, live. Fader 1 (Audio1): bottom → top stop, release. |
| S8 | `captures/dcmd__strip1_mute_then_strip2_select__press_release.pcap` | **Labeled (R4)**, live. Mute on fader 1 at t≈77.6 s, then Select on fader 2 at t≈79.1 s. |
| S9 | `captures/dcmd__meters__track1_siggen_m20db_insert.pcap` | **Labeled (R6)**, live. Signal Generator −20 dB inserted on track 1 (no transport). |
| S10 | `captures/dcmd__meters__track1_siggen_m06db.pcap` | **Labeled**, live. Track 1 Signal Generator changed to −6 dB. |
| S11 | `captures/dcmd__meters__track1_siggen_m40db.pcap` | **Labeled**, live. Track 1 Signal Generator changed to −40 dB. |
| S12 | `captures/dcmd__meters__track2_siggen_m16db__track1_m40db.pcap` | **Labeled**, live. Signal Generator copied to track 2, set to −16 dB; track 1 stays at −40. |
| S13 | `captures/dcmd__pt_quit__session_open.pcap` | **Labeled (R2b)**, live. PT quit with a session open; 60 s afterwards. |
| S3 | `captures/dcmd__coldboot_handshake__pt_launch.pcap` | **Labeled (R1)**, captured live on the host's en11. Console running with PT quit → console power-cycled → idle → PT launched → session opened. 222 s. |

## Endpoints (S1)

| MAC | Role | Status |
|-----|------|--------|
| `02:00:00:00:00:0a` | Host (also 192.0.2.126); sends all non-ack data | CONFIRMED (S1) |
| `00:a0:7e:00:00:01` | Unit announcing name `D-CMD-M` | CONFIRMED (S1) |
| `00:a0:7e:00:00:02` | Unit announcing name `D-CMD-F` | CONFIRMED (S1) |
| `M` = main unit, `F` = fader expansion | Role naming | HYPOTHESIS (from name strings only). Resolve: R1 |

## Transport

- Raw Ethernet II, ethertype **0x885F**, no IP. CONFIRMED (S1, 319/319 frames).
- Units send **untagged** frames. The VLAN 10 tag in S1/S2 came from the SPAN. CONFIRMED (S3, captured on the host's access port).
- Short messages are padded to the 46-byte Ethernet minimum; the header length field marks the real end. CONFIRMED (S1).

## Header (16 bytes, big-endian)

| Off | Size | Field | Status |
|-----|------|-------|--------|
| 0 | u16 | Total message length incl. header, excl. Ethernet padding | CONFIRMED (S1: equals captured length for every unpadded frame) |
| 2 | u16 | Checksum = sum of body bytes [16:len] mod 2^16 | CONFIRMED (S1: 319/319, S2: 1909/1909 match; header bytes not included) |
| 4 | u32 | Sender sequence number. Advances by the record count (byte 15), not by 1 per message | CONFIRMED (S1: e.g. seq 5 + count 0x17 → next seq 0x1c) |
| 8 | u32 | Ack number. In type 0xA0, echoes the seq of the message being acked | CONFIRMED (S1) |
| 12 | u16 | Always 0 in S1 | CONFIRMED value; meaning unknown |
| 14 | u8 | Message type (table below) | CONFIRMED as a discriminator; names are HYPOTHESES |
| 15 | u8 | Record count in body (type 0x00 host→device) | CONFIRMED (S1: 135/135 host data messages walk exactly) |

Sequence spaces:
- Host→unit seq restarts at 1 per unit per session. CONFIRMED (S1).
- Each unit has a single seq counter shared by announces and its broadcast data (e.g. M: 0x1ef announce → 0x1f0..0x1f4 SysEx → 0x1f5 announce). CONFIRMED (S1).
- Type 0x02 messages have a separate seq (1, 2, 3… per unit) and no acks for them appear in S1. CONFIRMED observation. HYPOTHESIS: unreliable stream (meters?). Resolve: R6.

## Message types (byte 14)

| Type | Dir | Body | Observed meaning | Status |
|------|-----|------|------------------|--------|
| 0xE0 | unit→bcast | 34 B announce | Announce while **unclaimed** | CONFIRMED (S3) |
| 0xE1 | unit→bcast | 34 B announce | Announce while **claimed** by a host (starts right after the unit acks 0xE2) | CONFIRMED (S3) |
| 0xB0 | host→bcast | none | Sent by the host at PT launch, 2 ms before its first 0xE2 | CONFIRMED (S3). Whether a unit *requires* it is untested (Phase 3) |
| 0xE2 | host→unit | none | **Claim**: the unit acks and switches 0xE0→0xE1. Uses host seq 1 | CONFIRMED (S3) |
| 0xE3 | host→unit | none | **Release**: on PT quit the host sends 0xE3 to both units in the same ms. The unit acks it and immediately switches to 0xE0 with the host MAC **zeroed** | CONFIRMED (S13). In S1, E3 followed by a fresh E2 = release + re-claim |
| 0xA0 | unit→host | none | Ack (ack field = acked seq). The only unit→host unicast type in S1 | HYPOTHESIS (strong) |
| 0x00 | host→unit | TLV records | LED, LED ring, display, and 7-segment writes | HYPOTHESIS (strong; see below) |
| 0x00 | unit→host | TLV records, one per message in S2 | Input events: switches, touches, encoder deltas | HYPOTHESIS (strong; see below) |
| 0x00 | unit→bcast | MIDI SysEx `F0 13 … F7` | Pre-session broadcast | HYPOTHESIS (see below) |
| 0x02 | host→unit | 260 or 68 B | **Meters**, see the Meters section. Not acked; separate seq | CONFIRMED (S9–S12) |

S1 contains no unit→host input events. S2 contains 181 of them (all type 0x00, one record each). Unit→host data seq starts at 1 per session, the same as host→unit. CONFIRMED (S2).

## Announce body (types 0xE0/0xE1, 34 B)

| Body off | Size | Content in S1 | Status |
|----------|------|---------------|--------|
| 0 | 6 | MAC of the claiming host. Zeroed on power-up (S3) and on a clean 0xE3 release (S13). It was still present in 0xE0 announces at the start of the live session (PT had quit before the capture started) | CONFIRMED values. HYPOTHESIS: MAC retained = the claim ended without 0xE3 (e.g. timeout or crash) |
| 6 | 4 | `00000003` | CONFIRMED value; meaning unknown |
| 10 | 4 | F: `0000000d`, M: `0000000c` | CONFIRMED value; HYPOTHESIS: unit/product ID |
| 14 | NUL-term | `v10.0.0.0` | CONFIRMED. HYPOTHESIS: firmware/protocol version |
| 24 | NUL-term | `D-CMD-F ` / `D-CMD-M ` (trailing space) | CONFIRMED |

## Data records (type 0x00), framing

Body = `count` records, each `[kind u8][len u8][...]`, where `len` covers the whole record. CONFIRMED (S1: 135/135 messages consumed exactly; record count == byte 15). The same framing holds unit→host (S2).

All records in S1 also match `[kind][len][addr_a][addr_b][value…]`. The field names are HYPOTHESIS.

| Kind | Len | Value seen | Count | Notes |
|------|-----|-----------|-------|-------|
| 0x00 | 5 | `00` (3769), `01` (82) | 3851 | HYPOTHESIS: LED/switch state |
| 0x02 | 13 | 9×`00` | 3 | |
| 0x03 | 6 | `0000` | 72 | |
| 0x04 | 8 | `00000000` | 297 | e.g. `04 08 NN 0c 00000000`, NN = 0..15, first record each burst |
| 0x05 | 11 | `[flag u8][6 ASCII]` | 364 | Text. HYPOTHESIS: 6-char scribble/display cell |
| 0x0A | 6 | `0000` | 3 | |
| 0x0B | 8 | `00000000` | 3 | |
| 0x12 | 5 | `01` | 3 | |

Each kind had a single length in S1. HYPOTHESIS: kind determines length.

`addr_a` ranges: F 0x00–0x0F (16 values), M 0x00–0x22 (21 values). HYPOTHESIS: strip/section index. Resolve: R3, R5.

Non-blank text (all to M, addr_a 0x1F, flag 0x01), by addr_b:
`1e "Open /"  1f "Sessio"  20 "241025"  21 "Open  "  22 "New   "  23 "Open  "  24 "Create"  25 "n     "  26 "Thrwwy"  27 "Recent"`
These look like Pro Tools Dashboard text ("Create Session", "Open Recent", a session named `241025 Thrwwy`?). HYPOTHESIS: S1 = Pro Tools launch to Dashboard. Cell layout (which addr_b is which display position) is unresolved. Resolve: R0, R5.

## Input events (unit→host, S2)

All are `[kind][len=5][addr_a][addr_b][value]`.

| Kind | Value | Meaning | Status |
|------|-------|---------|--------|
| 0x00 | `01` / `00` | Switch press/release, or knob touch/release | HYPOTHESIS (strong): presses come in 01→00 pairs about 70 ms apart; touches bracket encoder streams |
| 0x02 | `0x40 ± n` | Encoder delta, offset by 0x40 (`0x41` = +1, `0x3f` = −1) | HYPOTHESIS (strong): 0x40 never occurs in 128 samples (range 0x39–0x47); summed sign matches the direction of the host's displayed value in 43 of 45 updates, and both mismatches happen when the display switches to another knob. Step→dB scale is not constant, so Pro Tools may apply acceleration. Resolve: R7 |

Encoder sequence seen every time: `00 05 aa bb 01` (touch) → `02 05 aa bb Δ`… → `00 05 aa bb 00` (release).

## EQ section survey (live, 13:09:46–13:12:42, user narration)

All on D-CMD-M, `addr_a = 0x1a`. Knobs report touch (kind 0x00) + deltas (kind 0x02) at their own address.

| Band | Q | Freq | Gain | In | Mode |
|------|---|------|------|----|------|
| LF | `24` | `28` | `29` | `2a` | `25` (bell → shelf → HPF; LED shows LF vs HPF) |
| LMF | `2b` | `2c` | `2d` | `2e` | — (LED: LMF vs MF) |
| HMF | `33` | `34` | `35` | `36` | — |
| HF | `1a` | `3b` | `3c` | `3d` | `38` (bell → shelf) |

CONFIRMED by narration order (each knob turned left/right, In buttons pressed ×3). The 12 knob addresses equal the EQ ring
addresses PT drove in S2. Each knob also has an "auto" LED (address unknown).

Plug-in control buttons (also `a=1a`), pressed in this order after 13:12:24: `02 05 43 10 11 12 13 04 08 03 06 07 09 0b 0c 0d 0e 14`.
Narrated labels in order: cycle, bypass, page, window, compare, auto, safe, lock, save, save as, link, L, C, R, LS, LCRS, select, bypass.
HYPOTHESIS: one-to-one in that order. The tail (`0d` pressed twice, `0e`, `14`) needs individual confirmation.

## DYN section survey (live, 13:13:51–13:14:22, user narration)

D-CMD-M, `addr_a = 0x1b`. Knobs (multi-function labels): `1f` Knee/Hysteresis/Cut, `22` Ratio/Range/Freq, `25` Attack/Q,
`26` Release/Freq, `27` Gain/Hold/In, `2a` Threshold/Out. CONFIRMED (narration order; equals the S2 DYN ring addresses).

Plug-in control buttons use the **same addr_b codes as the EQ section** in the same narrated order, which corroborates both:
`02` cycle, `05` bypass, `11` compare, `10` window, `12` auto, `13` safe, `04` lock, `08` save, `03` save as, `06` link,
`07` L, `09` C, `0b` R, `0c` LS, `0d` surround format, `0e` (format bypass?), `14` select. Section-specific: page `43` (EQ) / `1e` (DYN);
DYN only: `39` external key, `3a` listen. The section also has meters (user; details pending the manual).

## Phase 3 echo test (driver-claimed, no PT init)

- **Input flows after a bare 0xE2 claim**: no PT setup burst is needed. CONFIRMED (live echo run 12:10:57–12:12:57: 107 encoder turns, fader moves/touches, switches on both units).
- Strip knob rows: `addr_b 0x0c` and `0x0d` on strip `a`. Encoder deltas ±1–3 per message at normal turning speed. **Strip knobs are touch-sensitive**: touch/release arrive as a switch (kind 0x00) at the knob's own address, like the EQ/DYN knobs in S2. CONFIRMED (echo runs: switch events at a/0x0d and a/0x0c bracketing turns). With the ring fix (15 LEDs, 4 counts/LED, CW = lower bit), the user confirmed the rings track correctly.
- Strip switches identified by lit LED on camera (each LED shares its switch's address): `0x45` red (Mute), `0x44` yellow (Solo?), `0x43` green (Select), `0x4e` upper-right green, `0x42` lower-right red (Rec?). Names other than Mute/Select are HYPOTHESIS by colour/position.

## Faders (S5–S7)

| Record | Dir | Layout | Meaning | Status |
|--------|-----|--------|---------|--------|
| kind 0x00, b=0x00 | unit→host | `00 05 [strip] 00 01/00` | Fader touch on/off. Bounces several times within ~100 ms on a worn sensor, so the bridge must debounce | CONFIRMED (S5, S7) |
| kind 0x01, len 6 | unit→host | `01 06 [strip] 00 [lo] [hi]` | Fader position, **10-bit = `hi << 2 \| lo`** (lo uses only bits 0–1). Sent about every 20–30 ms while moving | CONFIRMED (S7: bottom stop = 0 (`00 00`), top stop = 1023 (`03 ff`), monotonic in between) |
| kind 0x03, len 6 | host→unit | `03 06 [strip] 00 [lo] [hi]` | Motor fader target, same 10-bit encoding. PT echoes the reported position back while the fader is touched. **This echo is required**: on touch release the motor drives back to its last target, so a host that doesn't follow the hand snaps the fader back (seen in the Phase 4 bridge before the fix) | CONFIRMED (S7: echo values match the reported positions; S6: new tracks get `00 c1` = 772) |
| kind 0x05, b=0x07 | host→unit | text | While touched, the strip name cell shows the gain (`" -15.7"`); it reverts to the track name about 0.5 s after release | CONFIRMED (S7) |
| kind 0x04, b=0x0d | host→unit | `04 08 [strip] 0d 01000000` | Sent to every strip when tracks are created | HYPOTHESIS: pan ring centered |

PT position → dB (from S7 host text, i.e. PT's own taper): 4 → −127, 63 → −71.4, 126 → −45.2, 237 → −25.4, 383 → −15.7, 700 → −2.9, 772 ≈ 0.0 (unity), 895 → +5.7, 960 → +8.9, 1023 → +12.0. Position 0 displays `--` (−∞).

**Strip map** (S6, by track names): D-CMD-F strips 0x00–0x0F = faders 1–16 (Audio1–Audio16); D-CMD-M strips 0x00–0x07 = faders 17–24. CONFIRMED (S6).

The `F0 13 00 70 00 55 F7` ("U") broadcast was sent by **F** at the same instant as both fader touches in S5 (35.35 s, 45.73 s). HYPOTHESIS (revised): a unit emits "U" on its first touch or press after some inactivity, not on a 10 s timer. **Weakened by S8**: M sent "U" at 53.3 s and 76.4 s with no press on M, and F's Mute press at 77.6 s produced no "U". The trigger is unknown. Low priority, because the host never responds to it.

## Meters (type 0x02, S9–S12)

Body (to F, 260 B) = 4-byte header `06 04 7d 00` (meaning unknown, constant) + **16 strip slots × 16 bytes**. Slot n is at body offset `4 + 16·n`. CONFIRMED (S12: track 1 → offset 4, track 2 → offset 20).

| Slot off | Size | Content | Status |
|----------|------|---------|--------|
| 0 | u32 BE | **Bar**: thermometer bitmask, segments fill from bit 0 upward; the peak dot is ORed in while held | CONFIRMED (S9–S11: fill 0x3→0x7→0xf…; popcount tracks the level) |
| 4 | u32 BE | **Peak hold**: single bit at the held peak. PT clears it about 4 s after the level drops | CONFIRMED (S11: bit 22 held until t=19.93) |
| 8 | u32 BE | **Right-column bar** (second meter) | CONFIRMED (Phase 3 webcam, `docs/img/phase3_right_column_from_spare_bytes.jpg`: writing `000003ff` lit 10 right-column LEDs) |
| 12 | u32 BE | **Right-column peak**, ORed into the display like the left peak | CONFIRMED (same test: `000003ff` here also lit 10 LEDs) |

- Messages are sent **only on change**, about every 30–60 ms while the level moves, and are **never acked**. CONFIRMED (S9).
- **Column geometry: 32 LEDs per column, bit 0 = bottom (−60), bit 31 = red Clip LED**; bits ≈29–30 amber near the top. CONFIRMED (Phase 3 webcam, single bits 31/30/29/25/24/23: `docs/img/phase3_single_bits_31_30_29_25_24_23.jpg`). The driver controls every LED independently, so a top-down gain-reduction display = bits 30 downward.
- Steady sine level → segments lit: −40 dB → 3, −20 → 10, −16 → 13, −6 → 23. That is non-linear, about 2.9 dB/segment at the low end and about 1.1 dB/segment near the top. Top-of-scale segment count and the clip indicator are unknown.
- M receives 260 B and 68 B variants. M has 8 faders, so its slot use and the 68 B variant are unresolved (HYPOTHESIS: 68 B = 4 slots, e.g. master/center meters).

## Host→unit record semantics (S2)

| Kind/len | Example | Meaning | Status |
|----------|---------|---------|--------|
| 0x00/5 | `00 05 10 39 01` | LED at (a,b) on/off. **The address is the same as the switch it belongs to**: host writes `10 39` within 25 ms of each press of switch `10 39`. Value `02` (which PT wrote to some EQ LEDs in S2) shows **solid**, not flashing, on a strip Mute LED; no hardware flash value is known, so the bridge blinks by toggling | HYPOTHESIS (strong); value 02 = solid CONFIRMED by user on hardware |
| 0x04/8 | `04 08 1a 29 00800000` | LED ring as a u32 BE **one-hot bitmask**, at the same address as its encoder. **Ring = 15 LEDs on bits 31 (full CCW) … 17 (full CW), center = bit 24**: across every capture PT only lit bits 17–31, and pan center is bit 24 on every strip (`0d` rings). Clockwise = lower bit | HYPOTHESIS (strong): one bit set per update; bit index falls monotonically as the displayed value rises (+17.25 dB→bit 19 … −2.25 dB→bit 25) |
| 0x05/11 | `05 0b 1a 00 01 "4.50dB"` | 6-char text cell; byte 4 = flag (always 01 for non-blank) | HYPOTHESIS |
| 0x02/13 | `02 0d 14 00 14 79 30 5f 7e 7e 7e 00 00` | 7-segment display, a=0x14. Bytes match standard abcdefg glyphs (0x7e '0', 0x30 '1', 0x79 '3', 0x5f '6', 0x6d '2', 0x33 '4', 0x7b '9', 0x5b '5'); changes while transport runs | HYPOTHESIS: counter display. Digit order and format unresolved |
| 0x09/5, 0x12/5 | `09 05 00 00 00`, `12 05 18 1b 00` | Sent on presses of switches `18 05`/`18 06` | unknown |
| 0x0A/6, 0x0B/8 | `0a 06 1a 7d 0000`, `0b 08 1b 7d 00000000` | Sent on track select | unknown |

## Address map (inferred from S2)

| Unit | addr_a | addr_b | What | Status |
|------|--------|--------|------|--------|
| F | 0x00–0x0B | 0x07 | Strip text: track name (`Audio1`…`Audi12` for the 12 new tracks) | HYPOTHESIS (strong) |
| F | 0x00–0x0B | 0x06 | Strip text: parameter (`Pan LR`). Physically the display **beside the first knob** of the strip | CONFIRMED on hardware (`docs/img/phase3_scribble_cells_06_top_07_bot.jpg`) |
| F | strip | 0x07 location | The `0x07` name cell is the display **next to the fader's button group** | CONFIRMED on hardware (same photo) |
| F | strip | 0x05 | **Top-row display** (beside the second knob). Strips have three 6-char cells: 0x05 top, 0x06 middle, 0x07 bottom | CONFIRMED on hardware (`docs/img/phase3_scribble_cell_05_top_row.jpg`). Displays are blank again after a release/reclaim: the console clears them, so the host must redraw |
| F, M | strip | 0x43 | **Select** switch + LED. Pressing it makes PT light the LED and show the track name at M `10/45` and the plugin state on the EQ/Dyn displays | CONFIRMED (S8: F `01/43` = fader 2 Select) |
| F, M | strip | 0x45 | **Mute** switch + LED. The unit reports raw press/release; PT latches the state and drives the LED (2 ms after the press) | CONFIRMED (S8: F `00/45` = fader 1 Mute) |
| M | 0x10 | 0x45 | Text cell showing the selected track's name | CONFIRMED (S8) |
| M | 0x07 | 0x06/0x07/0x43 | M strip 7 mirrors the selected track (name, select LED) | HYPOTHESIS |
| M | 0x1A | 0x00 | EQ section display (`No Ins`, `MHChnS`, values in dB) | HYPOTHESIS (strong) |
| M | 0x1A | 0x24, 0x28, 0x29, 0x2b, 0x2c, 0x2d, 0x33–0x35, 0x1a, 0x3b, 0x3c | EQ encoders and their LED rings (inputs seen on 0x29, 0x2d, 0x35, 0x3c) | HYPOTHESIS (strong) |
| M | 0x1B | 0x00 | Dynamics section display | HYPOTHESIS (strong) |
| M | 0x1B | 0x1f, 0x22, 0x25–0x27, 0x2a | Dyn encoders and rings (inputs seen on 0x22, 0x26, 0x2a) | HYPOTHESIS (strong) |
| M | 0x10 | 0x39 | Switch toggling EQ+Dyn state (also drives `1d 0b`, `1a 10`, `1b 10` LEDs). Possibly plugin bypass/in | HYPOTHESIS |
| M | 0x18 | 0x05 / 0x06 | Switches; after `18 05` the 7-segment display counts up, so likely Play / Stop | HYPOTHESIS. Resolve: R8 |
| M | 0x1F | 0x1e–0x29 | Session info text (`Bit:`, `Sampl:`, ` 48000`, `File:`, `   WAV`, `DlyCmp`…) | HYPOTHESIS |

`MHChnS` matches the abbreviated name of the plugin you assigned. Each unit's address space is separate: F `00 43` and M `07 43` are different controls.

## Console switch test mode = wire addresses (2026-11-16, user reading the main-unit display)

The D-Command's own switch test mode shows `col NN row NN rgn NN id NN` for each press (main-unit switches only).
**`rgn` and `id` are the switch's wire address `a`/`b` in decimal**; `col`/`row` look like the physical grid. CONFIRMED by
six switches already known from captures:

| Switch | Test mode | Wire address |
|--------|-----------|--------------|
| Strip 17 Select | rgn 0 id 67 | `00/43` |
| Strip 17 Solo | rgn 0 id 68 | `00/44` |
| Play | rgn 24 id 06 | `18/06` |
| DYN Bypass | rgn 27 id 05 | `1b/05` |
| DYN Cycle | rgn 27 id 02 | `1b/02` |
| Strip 24 Trim | rgn 7 id 76 | `07/4c` |

So a switch survey needs no capture: read `rgn`/`id` off the display. LEDs share their switch's address.

## Main-unit survey, 2026-11-16 15:33–15:46 (live capture `captures/run/live2.pcap`, user narration)

| Address | Switch | Notes |
|---------|--------|-------|
| `18/03` `18/04` `18/05` `18/06` `18/07` | Rewind, FF, Stop, Play, Record | CONFIRMED |
| `18/11` | Back & Play | CONFIRMED (switch test mode rgn 24 id 17; corrects a narration-timing match to `18/1d`) |
| `18/0e` `18/0f` | "all the way left / right" (RTZ / End) | CONFIRMED by press order |
| `18/1d` | Loop Playback | CONFIRMED (test mode rgn 24 id 29) |
| `10/3b` … `10/40` | Global auto Write, Trim, Touch, Read, Latch, Off | CONFIRMED by press order |
| `10/1f` `10/20` | Do to Selected, Do to All | CONFIRMED |
| `10/2e` | Solo Clear | CONFIRMED |
| strip `46` `4c` `4e` `42` | Auto mode, Trim, Input Monitor, Rec Enable | CONFIRMED (strip 1) |
| `1a/2a` `1a/2e` `1a/36` `1a/3d` | EQ Filter In LF, LMF, HMF, HF | CONFIRMED |
| `1a/05` `1b/05` | EQ Bypass, DYN Bypass | CONFIRMED |

Counter-mode LEDs `14/05`–`14/08` (H:M:S:MS, H:M:S:F, Feet:Frms, Bars:Beats): `14/08` = Bars:Beats CONFIRMED (webcam); the other three
are mapped by order (HYPOTHESIS).

## Main-unit button sweep, 2026-11-16 16:08:10–16:10:28 (`captures/run/live2.pcap`, panel-level narration)

Every switch on the main unit, pressed once per panel in reading order. Names are the user's panel narration. Individual
labels are confirmed per switch (test mode `rgn`/`id`) only when a switch gets mapped.

| Panel | Addresses, in press order |
|-------|---------------------------|
| Strip mode button (×3) | `10/10` |
| Strip buttons, each M strip `00`–`07` | `12` `18`, `13` `19`, `21` `20`, `26` `23`, `27` `22` (pairs per row); encoder touch `0c`, `0d` |
| Page down/up, Inserts, Pan, Bypass, Spill | `10/04`, `10/1a` `1b` `1c` `1e`, `10/05` |
| Focus channel (Flip, Auto, Auto Enable, Switch Mode, …) | `10/13` `14` `16` `18` `15` `17` `19` |
| Middle section | `10/10` `11` `12` |
| Global section | `10/2c` `2d` `2e` (Solo Clear) `1f` `20` (Do to Sel/All) `30` `21` `22` `31` `34`–`3a`, `10/3b`–`40` (auto modes) |
| DYN knob touches | `1b/1f` `25` `27` `26` `22` `2a` |
| DYN buttons | `1b/04` `08` `07` `09` `0b` `03` `0c` `0d` `0e` `06` `14` `39` `3a` `12` `13` `11` `10` `02` `05` `1e` |
| EQ buttons | `1a/38` `25` (shape), `04` `08` `07` `09` `0b` `03` `0c` `0d` `0e` `06` `14` `12` `13` `11` `10`, In `2a` `2e` `36` `3d`, `02` `05` `43` |
| Transport area | `18/13` `15`–`1a` `1c`–`1f`, `18/0e`–`12`, `18/08` `01` `02`, `18/03`–`07`; jog wheel = encoder turns on `18/00` |
| Timeline: Counter, Link, Edit T-line | `20/04` `03` `02` |
| Assign: Outputs/Sends/Inserts, Make Active, Plug-in Auto | `10/0c`–`0f`, `10/06`–`09`, `10/0a` `0b` |
| Soft keys | `1f/18` `1a` `1c` `19` `1b` `1d`, `1f/00`–`04` `14`, `1f/05`–`09` `15`, `1f/0a` `0c` `0e` `10` `12` `16`, `1f/0b` `0d` `0f` `11` `16` `17` |
| Management: automation, up/down, go to, clear clip, all notes off | `1e/02` `01` `03`–`07` |
| Save, Redo, Undo, Window management | `1d/03`–`0b` |
| Nudge / Bank | `13/00` `01` `04` `05` |
| Zoom/Navigate, arrows, Zoom 1–5 | `19/00`–`0a` |
| Shift, Ctrl, Option, Alt | `21/00`–`03` |

## PT-driven session 2026-11-16 16:11–16:19 (`captures/dcmd__pt_native__section_meters_gr_auto_leds_transport_2026-11-16.pcap`)

Pro Tools in D-Command mode, user narrating; panel photos of the meter scales.

**EQ / DYN section meters** (records, not meter frames). CONFIRMED against the signal generator and the compressor:

| Record | Meaning |
|--------|---------|
| `0a 06 1a 7d [b1] [b2]` | EQ Output meter. Each byte is a bottom-up thermometer: bit 0 = −42, then −30, −18, −12, −6, −3, −1, bit 7 = 0 dB (panel label order). The bytes were always equal. Sig gen −20 → `03`, 0 dB → `7f` ("all but zero") |
| `0b 08 1b 7d [u32]` | DYN meters. Low byte = Output, same scale as EQ. Top byte = Gain Reduction drawn top-down: bit 31 = "0", then −1, −2, −3, −5, −7, −10, bit 24 = −20 (C/Lim labels; the Exp/G labels on the same LEDs are 0, −1, −3, −6, −12, −18, −30, −42). Bit 31 stays lit while a compressor is active, even with no reduction. 18 dB GR → `fe`. Compressor bypassed → top byte 0 |

The 68 B meter frame (header `07 44 7d 01`, words 0 and 2 stereo thermometers with peak bits, word 3 `80000000`) ran only 16:12:01–16:12:11. HYPOTHESIS: master/monitor meter (XMON-driven in this studio).

**LEDs** (switch address unless noted):

| LED | Address | Notes |
|-----|---------|-------|
| Strip auto WR / TC / LT / TM / RD | `47` / `48` / `49` / `4a` / `4b` on the strip | Touch/Latch = `48`+`49`; Off = none; WR flashes in Write (PT toggles it) |
| Pan-pot auto LED | `1f` on the strip (encoder address) | value 1 green (read), 2 yellow (armed), 3 orange (writing), per manual p.36 |
| Global auto mode | `10/3b`–`10/40`, mirrored at `11/3b`–`11/40` | Write flashes |
| Focus/auto-enable area | `10/14` `10/16` `10/18` (+ `11/`) | flash during Write |
| Group | `4d` on every strip | all-group enabled at 16:17:30 |
| Transport | `18/05` Stop (lit while stopped), `18/06` Play, `18/04` FF and `18/03` Rewind (lit while held), `18/07` Record (PT flashes it), `18/10` Back, `18/11` Back & Play (brief) | |
| Counter mode | `14/05` Min:Sec, `14/08` Bars:Beats | CONFIRMED (PT switched at 16:14:15) |
| Clear Clip | `1e/01` | |
| Edit / Mix window | `1d/09` Mix / `1d/0a` Edit (test mode) | exclusive |
| Nudge / Bank | own address | brief flash on press |
| `10/2c` + `11/2c` | | flashed after Play with an error; meaning unknown |

## Unit broadcast SysEx (type 0x00, unit→bcast)

Seen from M only, at t≈6 s, before any session existed:

```
f0 13 00 70 00 50 33 31 32 39 f7   "P3129"
f0 13 00 70 00 55 f7               "U"
f0 13 00 70 00 52 33 31 32 39 f7   "R3129"
f0 13 00 70 00 58 f7               "X"
```
F0…F7 framing is CONFIRMED. HYPOTHESIS: MIDI SysEx, with 0x13 as a manufacturer ID. Meaning unknown. In S2 only `F0 13 00 70 00 55 F7` ("U") appears, at t = 79.96, 91.30, 101.14 and 111.26 s, about every 10 s while the session is up. HYPOTHESIS: periodic status from M, not tied to button presses. Resolve: R2.

## Claim handshake (S3, CONFIRMED)

1. After power-on, each unit sends 0xE0 (host MAC = zeros) every 5–9 s. The unit seq restarts after power-on (first seen value: 2).
2. PT launch: the host broadcasts **0xB0** (seq 1), then sends **0xE2** (seq 1) to F. 2 ms later, F acks (ack=1) and immediately sends 0xE1 with the host MAC. M is claimed the same way 3 s later.
3. Host data starts at seq 2: `04 08 00 0c 00000000`, then the bulk state write. Type 0x02 starts its own seq at 1.
4. **Host keepalive**: when idle, the host sends each unit a header-only data message (`0010 0000 <seq> 00000000 0000 0000`: type 0x00, count 0, empty body) every **30.0 s**, on a separate timer per unit (S4: M at 2.38/32.41/62.44 s, F at 25.78/55.81 s). The unit acks it. CONFIRMED (S4). The S3 silences of more than 10 s are consistent with a 30 s timer. Unit-side timeout: in a Phase 3 run (12:04–12:07, driver crashed before releasing D-CMD-M), M dropped to 0xE0 **≈43 s after the last keepalive**, keeping the host MAC in the announce. HYPOTHESIS: the timeout is between 30 and 45 s, and a MAC kept in 0xE0 = claim ended by timeout, not by 0xE3.
5. **Seq advances by max(count, 1)**: the empty keepalive still takes one seq number. CONFIRMED (S4: 6058→6059→6060).
6. While idle, units send nothing but 0xE1 announces (every 5–9 s) and acks. CONFIRMED (S4).

## Observed session sequence (S1, both units)

1. Units broadcast 0xE0 announces, irregular interval (~1.5–10 s).
2. t=2.36 host broadcasts 0xB0. Units keep sending 0xE0 for another ~15 s, so the 0xB0 did not trigger an immediate bind.
3. t=17.65 (F) and t=19.14 (M): the unit switches to 0xE1 (host MAC in body). Host replies 0xE2 seq=1, unit acks.
4. Next announce cycle: host sends 0xE3 seq=2 → ack. Unit sends another 0xE1 → host sends 0xE2 seq=3 → ack.
5. Host bulk-writes state: for addr_a = 0..15, `04 08 NN 0c 00000000` followed by a 243–297 B burst of records. All are acked one by one, roughly 1 ms per round trip.
6. Type 0x02 messages are interleaved, with no acks for them.

HYPOTHESIS: steps 3–4 are the bind/handshake. A Phase 3 driver can replay them once R1 and R2 confirm the trigger conditions.

## Open questions (priority order)

1. What action was S1? (R0)
2. Minimal handshake: is 0xB0 required, or does the host only need to answer 0xE1? What triggers E2 versus E3? (R1, R2)
3. Fader position and touch format (no fader events in S1 or S2). Encoder and switch formats are strongly supported by S2. (R3, R4, R7)
4. Fader motor command and position encoding. (R3)
5. LED record addressing. (R5)
6. Display cell addressing. (R5)
7. Meters: resolved for F strips (see Meters). Open: M's 68 B variant, stereo slot half, clip indicator.
8. Keepalive or timeout behavior: what happens when the host goes silent? (R2)
