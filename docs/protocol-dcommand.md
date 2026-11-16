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

## Endpoints (S1)

| MAC | Role | Status |
|-----|------|--------|
| `02:00:00:00:00:0a` | Host (also 192.0.2.126); sends all non-ack data | CONFIRMED (S1) |
| `00:a0:7e:00:00:01` | Unit announcing name `D-CMD-M` | CONFIRMED (S1) |
| `00:a0:7e:00:00:02` | Unit announcing name `D-CMD-F` | CONFIRMED (S1) |
| `M` = main unit, `F` = fader expansion | Role naming | HYPOTHESIS (from name strings only). Resolve: R1 |

## Transport

- Raw Ethernet II, ethertype **0x885F**, no IP. CONFIRMED (S1, 319/319 frames).
- 802.1Q-tagged on VLAN 10 in S1, but that tag comes from the switch/SPAN setup and not from the protocol. HYPOTHESIS: units send untagged. Resolve: R1 on an untagged access port.
- Short messages are padded to the 46-byte Ethernet minimum; the header length field marks the real end. CONFIRMED (S1).

## Header (16 bytes, big-endian)

| Off | Size | Field | Status |
|-----|------|-------|--------|
| 0 | u16 | Total message length incl. header, excl. Ethernet padding | CONFIRMED (S1: equals captured length for every unpadded frame) |
| 2 | u16 | Checksum = sum of body bytes [16:len] mod 2^16 | CONFIRMED (S1: 319/319 match; header bytes not included) |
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
| 0xE0 | unit→bcast | 34 B announce | Periodic announce before the unit is bound to a host | HYPOTHESIS |
| 0xE1 | unit→bcast | 34 B announce, first 6 B = host MAC | Announce after binding to `02:00:00:00:00:0a` | HYPOTHESIS (MAC match CONFIRMED) |
| 0xB0 | host→bcast | none | Host discovery probe (seen once at t=2.4 s) | HYPOTHESIS |
| 0xE2 / 0xE3 | host→unit | none | Session control. Host sends E2 on seeing E1; E3 also seen | HYPOTHESIS. Resolve: R1, R2 |
| 0xA0 | unit→host | none | Ack (ack field = acked seq). The only unit→host unicast type in S1 | HYPOTHESIS (strong) |
| 0x00 | host→unit | TLV records | Display/LED/control state writes | HYPOTHESIS |
| 0x00 | unit→bcast | MIDI SysEx `F0 13 … F7` | Pre-session broadcast | HYPOTHESIS (see below) |
| 0x02 | host→unit | 260 or 68 B, bytes 4+ all zero in S1 | Possibly meter frames | HYPOTHESIS. Resolve: R6 |

**No unit→host input events appear in S1** (all unit→host unicast frames are 16-byte 0xA0 acks), so nobody touched the console during S1. Every input-side question is still open.

## Announce body (types 0xE0/0xE1, 34 B)

| Body off | Size | Content in S1 | Status |
|----------|------|---------------|--------|
| 0 | 6 | 0xE0: zeros. 0xE1: host MAC | CONFIRMED |
| 6 | 4 | `00000003` | CONFIRMED value; meaning unknown |
| 10 | 4 | F: `0000000d`, M: `0000000c` | CONFIRMED value; HYPOTHESIS: unit/product ID |
| 14 | NUL-term | `v10.0.0.0` | CONFIRMED. HYPOTHESIS: firmware/protocol version |
| 24 | NUL-term | `D-CMD-F ` / `D-CMD-M ` (trailing space) | CONFIRMED |

## Data records (type 0x00, host→unit)

Body = `count` records, each `[kind u8][len u8][...]`, where `len` covers the whole record. CONFIRMED (S1: 135/135 messages consumed exactly; record count == byte 15).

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

## Unit broadcast SysEx (type 0x00, unit→bcast)

Seen from M only, at t≈6 s, before any session existed:

```
f0 13 00 70 00 50 33 31 32 39 f7   "P3129"
f0 13 00 70 00 55 f7               "U"
f0 13 00 70 00 52 33 31 32 39 f7   "R3129"
f0 13 00 70 00 58 f7               "X"
```
F0…F7 framing is CONFIRMED. HYPOTHESIS: MIDI SysEx, with 0x13 as a manufacturer ID. Meaning unknown. HYPOTHESIS: a local button/event on M before the host bound to it. Resolve: R0.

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
3. Unit→host input event format: fader, touch, encoder, switch. (R3, R4)
4. Fader motor command and position encoding. (R3)
5. LED record addressing. (R5)
6. Display cell addressing. (R5)
7. Meter format: type 0x02? (R6)
8. Keepalive or timeout behavior: what happens when the host goes silent? (R2)
