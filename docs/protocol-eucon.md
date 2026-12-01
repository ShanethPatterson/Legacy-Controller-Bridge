# EUCON protocol notes

Status tags follow docs/protocol-dcommand.md (CONFIRMED with a cited capture, or HYPOTHESIS).

## Sources

| ID | File | Notes |
|----|------|-------|
| E1 | `captures/ipadctl__app_launch_connect__pt_quit.pcap` | Avid Control app (iPad, 192.0.2.124) launched and connected to EuControl 2026.4.0.23 on the Mac. PT quit. Captured live on en0 + en11 (iPad MAC + all mDNS). An older app connection (Mac:52923 → iPad:50678, SYN not captured) was still alive at the start. |
| E2 | `captures/ipadctl__app_launch_connect__pt_quit__run2.pcap` | Same as E1, repeated after closing the app (new connection Mac:53273 → iPad:50691). Used to diff the handshake. |
| E3 | `captures/ipadctl__fader1_unity_to_neginf_to_plus12_to_unity__real.pcap` | PT frontmost, 24-track session. iPad fader 1: unity → −∞ → +12 → unity, three separate touches. Extracted by wall clock (11:23:20–11:23:45) from the raw live files. The labeled cut `…__pt_front.pcap` missed the move (it happened before the reset) and only holds the tail. |
| E5 | `captures/ipadctl__ch1_mute2_solo2_sel2then1_pan_LRC_fader_reset.pcap` | Wall clock 11:26:16–11:27:00, PT frontmost. Narrated order: ch1 Mute ×2, Solo ×2, Select ch2, Select ch1, pan hard L, hard R, center, fader reset to unity. Event times below are from this file. |
| E6 | `captures/ipadctl__meters__ch1_siggen_m20db.pcap` | Last ~150 s before 11:39:02. Signal Generator on ch 1 set to −20 dB. Ch1 meter: a run of −89.63 dB, then a steady −19.99 dB (the user attributes the earlier −89.63 dB to a plugin's noise floor before the signal started, so it's a real level and not an artifact). |
| E7 | `captures/ipadctl__eq_page__ch1_chanstrip_bands_freq_gain_q.pcap` | 11:40:50–11:42:16, PT frontmost, plugin **bx_console SSL 4000 E** on track 1, Avid Control EQ page. Narrated: LF freq ↓↑, LF gain ↓↑ + reset, LMF freq ↓↑, LMF gain ↓↑ (several tries), HMF freq/gain, HF freq/gain ↓↑, then select buttons; LMF freq switched to Q, Q ↑ then ↓. |
| E8 | `captures/ipadctl__meters__ch1_gate_gr_bypass_on_range3db.pcap` | 11:43:05–11:43:40. Ch1 Signal Generator −20 dB into the bx_console **gate** (range 20 dB). User: gate bypassed ≈11:43:14, back on ≈11:43:20, range reduced to 3 dB ≈11:43:26. User reports the ch1 signal meter on the iPad showed **nothing**; only the GR meter was lit. |
| E9 | `captures/ipadctl__dyn_page__ch1_bxconsole_comp_exp_all_knobs.pcap` | 11:45:55–11:47:30. Select ch1 → channel page → **Dynamics** (bx_console). Narrated: C release ↓↑, C attack off/on, C ratio 5:1 → 1:1 → ∞:1, C threshold → −20 then reset to +10, X release 0.1–4 s, X attack off/on, X ratio 0 / −30 dB, X threshold −60 → +10, then each knob's "in" and "select" buttons (no effect), then Sends. |
| E10 | `captures/ipadctl__sends_page__ch1_sendA_assign_mute_level.pcap` | 11:48:00–11:48:55, Sends page ch1. Send A assigned to bus BAND.L (default −∞); send disabled/re-enabled ≈11:48:18–20; send level −∞ → +12 → (double-tap tried, no effect) → 0 dB. |
| E11 | `captures/ipadctl__fader17_neginf_plus12_unity.pcap` | 11:51:40–11:52:23. iPad on the Pro Tools layout, track 17 fader −∞ → +12 → unity (user narration, 11:51:49 onward). |
| P1 | `captures/ipadctl__pt_probe1__new_delete_track_2026-11-18.pcap` (+ `.markers.jsonl`) | iPad (198.51.100.8) connected to EuControl, TEST session (32 tracks). Pro Tools driven by `tools/pt_probe.py --observe` via Accessibility; markers give each step's wall-clock window: new track (after the selected track 16), delete it. |
| I2 | `captures/ipadctl__fader_view_knobsets_folders_2026-11-18.pcap` | From 11:35:21 (Mac clock; iPad ~9 s behind). Stereo track (obj 0x1b): right pan to center, hard right, hard left (11:36:51–11:37:09); folder "STEREO TRACK" (obj 0x19, two stereo members 0x1a/0x1b) renamed on the iPad (11:37:19), closed in Pro Tools (11:37:31), opened and closed from the iPad's folder icon (11:37:58, 11:38:05). |
| I1 | `captures/ipadctl__inserts_page_plugins_2026-11-18.pcap` | From 11:25:04 (Mac clock; the iPad clock reads ~9 s earlier). Track 16 with plug-ins in all 10 slots. Inserts page (11:29:56), open slot a EQ3 7-Band and page its parameters (11:30:11–15), back, open slot f IVORY5 and page (11:30:21–25), turn knobs; config: slot a → plugin → Harmonic → AIR Enhancer → In (11:30:33–48). An earlier 11:20–11:24 session was not recorded. |
| S2 | `captures/ipadctl__softkey_page_view_2026-11-18.pcap` | From 11:11:51 (Mac clock). iPad soft-key grid: "menu" key (top-left) to page 6 and back to page 1 (11:12:36, 11:12:38); then channel page → Sends, config mode, send a assigned to bus PRINT (11:14:08), level 0 → −6 dB, send b to output M One L (11:14:45), sends c–h assigned in Pro Tools (11:14:54–11:15:12). |
| S1 | `captures/ipadctl__softkey_save_confirm_lit_2026-11-18.pcap` (+ markers) | Session made unsaved by two Loop Playback menu toggles (11:04:20–29), then the user double-tapped the iPad's Save soft key (Mac clock 11:04:49.66 / 49.92; the iPad clock reads ~9 s earlier) and reported the lights. |
| P2 | `captures/ipadctl__pt_probe2__tracks_save_transport_2026-11-18.pcap` (+ markers) | Same setup: new track, Make Inactive, Make Active, Delete, File > Save Session, Options > Loop Playback ×2. The record/stop/end/RTZ keystroke steps had no effect (Cmd+Space is Spotlight's shortcut); no transport data from them. |
| E4 | `captures/ipadctl__fader1_move__idle15s_pre_5s_post.pcap` | Repeat of E3 with a structured window, extracted by wall clock 11:25:00–11:25:30: 15 s idle, fader 1 −∞ / +12 / unity moves (three touches, t=17.5–24.1 s), 5 s idle. |

## Phase 1 gate

| Question | Answer | Evidence |
|----------|--------|----------|
| Transport | **TCP**. EuControl is the **client** and connects to the surface. Two connections per surface, both to the port advertised in mDNS | CONFIRMED (E1) |
| Discovery | mDNS/Bonjour. The surface advertises `_EuConProxy._tcp` (instance `Avid Control (Avid Control-E6F3) E6F3`, SRV port 51251). EuControl advertises `_avid-dof._tcp` instances `EUCON_MC`, `EUCON_Workstation`, `EUCON_Node_Observer`, each suffixed with `60-3E-5F-8A-28-F4` | CONFIRMED (E1) |
| Plaintext? | **Yes** for this device: entropy 2.0–2.8 bits/byte on every TCP flow, no TLS record headers, readable strings (`2026.4.0.23`, `Shanes-MacBook-Pro-2024`, `Connected`, `Avid Control-E6F3`, `Arial Bold`, icon names) | CONFIRMED (E1, `analysis/entropy.py`) |
| Device authentication | **No in-band challenge/response.** The only enrollment is a one-time manual **"Add"** of the surface in EuControl, which the user reports doing once (likely a whitelist keyed on the surface's identity; what EuControl stores is unknown) | CONFIRMED (E1 vs E2, see below) |
| Hardware Artist surfaces use the same protocol? | Unknown | Needs one `artistctl__eucontrol_launch…` capture |

## Connection setup (E1, connection Mac:53106 → iPad:51251)

| t (s) | Dir | Bytes | Content |
|-------|-----|-------|---------|
| 41.101 | Mac→iPad | SYN | EuControl connects to the SRV port |
| 41.123 | iPad→Mac | 8 | `00 03 1c 00 00 00 00 00`: surface speaks first |
| 41.133 | Mac→iPad | SYN | **Second connection** to the same port (53107). Afterwards the iPad sends only `03 00 00 00` on it, about every 5 s. HYPOTHESIS: heartbeat channel |
| 41.149 | Mac→iPad | 111 | Client hello: `80 17 00 00 00 00 00 17`, then length-prefixed strings `"2026.4.0.23"`, `"Shanes-MacBook-Pro-2024"`, and MAC `60 3e 5f 8a 28 f4` |
| 41.155 | iPad→Mac | 80 | Surface reply: `0b 54 38 05 00 00 00 50 …`, contains `c0 00 02 7c` (= its IP 192.0.2.124) and `e6 f3` (its name suffix) |
| 41.171+ | Mac→iPad | ~93 KB | State stream: runs of 8-byte records such as `00 13 0c 00 00 00 00 01`, plus strings (`Connected`, font names, icon names) |

The surface reply has several 8-byte little-endian values such as `68 d4 29 07 01 00 00 00` (0x10729d468). These look like process-memory pointers, i.e. uninitialized struct fields. **When diffing two runs, expect these to differ even if there is no challenge.**

## Handshake diff, E1 vs E2

- Surface greeting (8 B): identical.
- Client hello (111 B): differs only at offsets 55–56, 64 and 87–88. Each sits inside an 8-byte little-endian value of the form `0x0000000c_xxxxxxxx`, i.e. process heap pointers. Version, hostname and MAC are identical.
- Surface reply (80 B): differs at bytes 2–3 (`38 05` vs `66 07`, unexplained) and inside pointer-shaped LE64 values.
- **The client's next 4,861 bytes after the hello are byte-identical across runs.** The first difference, at stream offset 4972, is a single byte (`0x32`→`0x33`) inside a record, which looks like a counter or state value. A challenge/response would make the client's first post-hello bytes depend on per-run surface values; they don't.

Verdict: EUCON (Avid Control app ↔ EuControl 2026.4.0.23) is **plaintext with no cryptographic device authentication**. Gate passed for this device type. The remaining gate risk is that hardware Artist surfaces could identify or handshake differently (see the open request in capture-requests.md).

## Environment constraints

- **Pro Tools runs either D-Command or EUCON, not both**: enabling EUCON in Peripherals disabled the D-Command (reported by the user). The bridge must replace the D-Command connection entirely.
- **EuControl follows the frontmost app.** Switching focus away from PT re-targets the surface and causes a large re-sync burst (about 5,600 packets). Keep PT frontmost during captures.

## Control messages, `0x82` (E3)

Fixed 16 bytes, the same format in both directions:

| Off | Size | Field | Status |
|-----|------|-------|--------|
| 0 | u8 | `0x82` | CONFIRMED (E3) |
| 1 | 3 | Flags. In E3 the surface sent `00 00 03` and EuControl `00 00 00`, but E5 shows the surface sending `00 00 00`, `00 00 01` and `00 00 03`, and bulk messages with `4b 01 54`, `49 01 28`, `59 00 00` | Meaning unknown. **Do not treat it as a direction flag** |
| 4 | u32 BE | Object, = channel strip (1 = fader 1 / Audio1) | HYPOTHESIS (strong) |
| 8 | u32 BE | Parameter: **9 = fader**, **12 (0x0c) = fader touch** | CONFIRMED (E3) |
| 12 | u32 BE | Value | CONFIRMED (E3) |

- **Fader (param 9): 10-bit, 0..1023.** The trajectory 735 → 0 → 1023 → 747 matches the narrated unity → −∞ → +12 → unity, and the turning points line up with the touch on/off times. CONFIRMED (E3).
- **Touch (param 12)**: 1 on touch, 0 on release, three pairs at 10.36/12.47, 13.40/15.09, 15.93/17.36 s. CONFIRMED (E3). Reproduced in E4: iPad 715 → 0 → 1023 → 763, three touch pairs.
- **EuControl echoes touch** (param 12) back to the surface within ≤10 ms of each change. CONFIRMED (E4: all six transitions echoed).
- **Idle traffic (E4, t=0–17 s)**: the surface sends only the 4-byte heartbeat, while EuControl streams about 4 KB/s to the surface continuously with transport stopped. Content not yet decoded (mostly 912-byte segments). HYPOTHESIS: meters/display refresh.
- **EuControl echoes** param 9 back to the surface (663 messages, same format, flags `00 00 00`). The echo before the move was 750. HYPOTHESIS: **EUCON unity = 750** (D-Command unity = 772, so the bridge may need a taper map). Resolve: set unity exactly in PT (option-click) and read the echo.
- **Unity = 750.** A fader reset on the iPad (param 89, see below) made EuControl report param 9 = 750 (after a transient 762). CONFIRMED (E5, 11:26:58.07). D-Command unity is 772, so **the bridge needs a taper map**, not a copy.

### Parameter table (object = channel strip)

Columns: surface → EuControl ("command") and EuControl → surface ("state").

| Param | Command (surface sends) | State (EuControl sends) | Status |
|-------|-------------------------|-------------------------|--------|
| 9 | Fader value 0..1023 | Fader value echo; 750 = 0 dB | CONFIRMED (E3–E5) |
| 12 | Fader touch 1/0 | Touch echo | CONFIRMED (E4, E5) |
| 13 | **Mute** press: value 1 per tap, no release message | Mute state 1/0 (toggled by PT) | CONFIRMED (E5: taps 11:26:18.63/23.20 → state 1 then 0) |
| 14 | **Solo** press: value 1 per tap | Solo state 1/0. While ch1 was soloed, EuControl also set **obj 2 param 13 = 1** | CONFIRMED (E5: 29.86/33.20). Why obj 2 changes is unknown (implicit solo-mute?) |
| 18 | **Select** press: value 0, flags `00 00 03` | **Selection state for every track (1/0)**, multi-select included; deselection is reported | CONFIRMED (Phase 4 bridge dump: with tracks 5 and 7 selected in PT, param 18 = 1 on exactly those two objects and 0 on the other 27) |
| 17 | n/a | Set on one selected track only (focus/primary selection), not the selection set. The earlier "select state" reading was wrong | CONFIRMED (bridge dump: only track 5 of the 5+7 selection had 17 = 1) |
| 18 | Select **value 1** = add/remove the track, **value 2** (and 3) = extend the range from the selection to it | — | CONFIRMED (L1 14:24:58–25:01: T1 selected, T3 value 1 → T1+T3, value 2 → T1–T3) |
| 50 | n/a | Track type: Audio 1, MIDI 2, Instrument 3, Master 5, Aux 6, VCA 8, Folder 13 | HYPOTHESIS strong (L1 14:24:57, one track of each type) |
| 27 | n/a | Track colour (ARGB as signed i32; equal on same-colour tracks) | HYPOTHESIS (L1 14:24:57) |
| 27 | n/a | Track colour, packed into a negative i32 (likely ARGB); tracks of the same colour share a value | HYPOTHESIS |
| 44 | **Pan** knob gesture value. 500 at touch start; runs outside 0..1000 (signed i32 seen: −137, 1046) | n/a | HYPOTHESIS: per-gesture accumulator around 500; relative vs absolute unresolved |
| 46 | Pan knob touch 1/0 | n/a | CONFIRMED (brackets every param-44 run) |
| 65 | n/a | **Pan position**: high 16 bits = u16, **0 = hard L, 0x8000 = center, 0xFFFF = hard R**; low 16 bits are 0 | CONFIRMED (E5: 0x0000 at hard L 48.51, 0xFFFF at hard R 54.42, 0x8000 after center 56.50) |
| 63 / 64 | n/a | Re-sent (0 / 1) alongside every pan and select update | unknown |
| 89 | **Reset to default** (sent with a touch on/off, value 0) | → param 9 = 750 | CONFIRMED (E5, 11:26:58.06) |
| 61 | Burst of 14 × value 1, flags `49 01 28`, right before the pan gestures | n/a | unknown (HYPOTHESIS: knob/page focus) |
| 2, 3 | Bulk for objects 1..24 at 11:26:15 (flags `4b 01 54` / `00 00 00`) | n/a | unknown (HYPOTHESIS: re-sync when PT came to the front) |

Note the asymmetry: Select is **commanded** with param 18 and **reported** as param 17, and pan is commanded with 44 and reported as 65. An emulated surface sends the command params and renders the state params.

## Framing (E1–E5)

**Correction (Phase 4, bridge dumps):** three earlier rules were wrong: `0c` is a 4-byte message (carries the per-session counter seen in the handshake diff), `93` is 12 bytes, `99` is fixed 12 bytes. The wrong sizes produced 4-byte misalignments that 8-byte `00` records absorbed invisibly. Validation is now 370,606 messages over all captures and bridge dumps, with zero misaligned `00` records (group byte 0).

Each TCP stream is a back-to-back sequence of messages with **no outer envelope**. The first byte (lead) decides how the size is found. All multi-byte integers are big-endian. CONFIRMED: `analysis/eucon.py` frames **every** byte of all 16 reassembled streams in E1–E5 (≈2.8 MB, 24 lead types). The only exceptions are the points where tcpdump missed segments, which is a capture gap, not a framing failure. The table lives in `analysis/constants.py` (`EUCON_*`).

| Size rule | Leads |
|-----------|-------|
| Fixed | `00`=8, `03`=4, `04`=4, `0c`=4, `23`=4, `0a`=80, `82`=16, `83`=12, `8d`=20, `90`=52, `93`=12, `99`=12 |
| u32 total length at offset 4 | `80 84 87 88 89 8a 8b 8c 95 9a 9b 9c 9e 9f 0b 0d` (`9e`: EuControl → surface, e.g. `9e 2b 00 01 0000002c …` carrying a memory location name "Marker 1 Is This", soft key capture 2026-11-16 21:05:51; meaning of the other fields unknown) (E11: surface → EuControl `9b` ×4, 24 B, e.g. `9b 08 03 00 00000018 ffffffff 00000000 01020000 45510000`; EuControl → surface `9c` ×2, 32 B, and `9f` ×40, 72 B, after them. Meanings unknown. The whole E11 capture frames with these rules) (`8c`: one 12 B instance `8c 00 03 00 0000000c 00000000`, then `80 05` "Pro Tools 26Mac"; bridge dump 2026-11-16 14:27:49. Length rule HYPOTHESIS from one sample, but the rest of that dump frames cleanly with it) |
| u32 total length at offset 12 / 16 / 20 | `86` / `8e` / `8f` |
| header + u32 payload length | `96`: 16 + len@12 |

Message shapes decoded so far:

| Lead | Layout | Meaning | Status |
|------|--------|---------|--------|
| `00` | `00 [grp] [idx] [sub] [u32 value]` | Small state records (e.g. `00 13 xx 00 0000000v`, `00 06 nn 01 …`) | framing CONFIRMED; meaning unknown |
| `03` / `04` / `23` | 4 bytes | `03` = heartbeat on the 2nd connection. **`23 00 00 00` = surface goodbye**: the last message of every captured iPad session (sent when the app closes). Replaying it makes EuControl close the connection within ~0.5 s | `03` CONFIRMED (E1); `23` CONFIRMED (Phase 4 automated bisection: a 316-message prefix kept the connection, 317 = +goodbye closed it); `04` unknown |
| `0a` / `0b` | 80 B | Client hello struct / surface reply (`0b` has len@4 = 80) | CONFIRMED (E1, E2) |
| `0d` | len@4 | Surface → EuControl, contains the name `Avid Control-E6F3` (1028 B) | HYPOTHESIS: device descriptor |
| `80` | `80 [sub] 00 00 [u32 len] [u32 strlen] [string]` | String message (`2026.4.0.23`, `Connected`, `Pro Tools 26Mac`) | CONFIRMED |
| `82` | `82 [3 flag B] [u32 obj] [u32 param] [u32 value]` | Control value/command (see the parameter table) | CONFIRMED |
| `86` | `86 000000 [u32 obj] [u32 param] [u32 len] [u32 strlen] [text]` | Text value for a control, e.g. obj 1 param 11 = `"  1.3 dB"` (fader readout) | CONFIRMED shape; param meanings HYPOTHESIS |
| `8e` / `8f` | header + len@16 / len@20, then strlen + string | Labels / definitions (`"Pan"`, `"NEW\r\nWINDOW"`, icon names, `"Arial Bold"`); `8f 02 nn kk` sent per strip | HYPOTHESIS: layout description pushed to the surface at connect |
| `89` | len@4, icon name + binary | Icon/image data | HYPOTHESIS |
| `87` | len@4, e.g. `87 02 03 00 0000003c ...` (60 B) | Sent by EuControl as a subscribed track snapshot starts (6–8 per connection) | Length rule CONFIRMED (bridge dumps 36 and 37 frame completely with it). Meaning unknown. Before the rule, the bridge dropped each snapshot along with it (run 26: 32 KB; run 37: 36 KB) |
| `95` | `95 000000 [u32 len] [u32 count] [count × (level u8, object u8, 00 00)]` | **Live channel level stream**, about 30 msgs/s while audio plays (all tracks, or single-entry updates). Level = low 7 bits: 0 = silence, **85 = −20 dBFS, 127 = 0 dBFS**; **bit 7 = clip** | Layout CONFIRMED (E6: ch1 −20 dB → `55 01 00 00`). 0 dB = 127 CONFIRMED (bridge dump, live sig-gen sweep 2026-11-16 13:39). Bit 7 = clip CONFIRMED (bridge drives the Clip LED from it; user verified on hardware). Linear dB between and below the anchors: HYPOTHESIS. The `9a 01` level records only change slowly (held), so the bridge meters from `95` |
| `9a` | `9a [sub] 00 00 [u32 len] [records]` | Container; with sub `01` holds 20-byte **meter records**: `10 01 00 00 [u32 channel] 08 00 30 0f [i32 level] 00000000` | Meter level = **i32 in 1/100 dB**: CONFIRMED (E6: ch1 Signal Generator −20 dB → `-1999` = −19.99 dB; silent channels `-14400` = −144.00). **Which tap point is HYPOTHESIS**: in E8 this record stayed at −19.99 while the gate was cutting 20 dB and the iPad signal meter showed nothing, so it is probably pre-insert/input, not post-fader. Resolve: same tone with no plugin, fader at −10 dB. Bytes 16–19 = `00000000` when silent, `00 ab ab ab` (with a few variants) when signal is present: meaning unknown. Bytes 8–11 always `08 00 30 0f` |
| `99` | fixed 12 B `99 00 ff 05 00 05 01 00 00 00 03 97` | Sent at a PT focus change, followed by ordinary messages. Bytes 8–11 are **not** a length: two instances carry the same value but are followed by different amounts of data | CONFIRMED |

## Meter container records (E8)

`9a 01` containers hold back-to-back records with lead `0x10`; the size depends on the second byte:

| Record | Size | Layout | Meaning | Status |
|--------|------|--------|---------|--------|
| `10 01 00 00` | 20 | `[u32 channel] 08 00 30 0f [i32 level 1/100 dB] [4 B flags]` | Channel level (see above) | CONFIRMED framing |
| `10 03 00 00` | 28 | `[u32 obj = 0x1000_0000 + channel] 18 00 00 01 [80 00 00 00] [u32 GR] [u32 232] [u32 232]` | **Gain-reduction meter**. 255 = no reduction; ≈152 at −20 dB GR; rises toward 242 as range goes to −3 dB | CONFIRMED tracks GR (E8: 255 exactly while bypassed 12.15–16.89; ~152 with the gate on; a 153→242 ramp during the range change). The dB curve is HYPOTHESIS (≈5.1 steps/dB near −20, ≈4.3 near 0). The last two fields are constant 232 (unknown) |

**Bridge implication:** GR for the D-Command second-meter idea is available per channel from EuControl.

## Plugin / EQ page knobs (E7)

Knobs on a plugin page use **`0x8d`** (20 B), not `0x82`:

```
8d [kind] [grp] [knob] 00 [ctx 3 B] [8 × 00] [i32 value]
```

| Direction | kind | Meaning | Status |
|-----------|------|---------|--------|
| surface → EC | `02` | Knob gesture value = **absolute target position** (0..999 scale of kind `64`), computed by the surface as *current position + finger travel* and **not clamped** (−268…1358 seen); EuControl clamps | CONFIRMED (E10: a send at −∞ starts its gesture at 6 and ends at 751 = 0 dB, the fader unity value; E7 EQ gestures start near 500 because those knobs sat at center, and each gesture continues from the previous end). Supersedes an earlier "relative" reading |
| surface → EC | `00` | Knob touch 1/0 | CONFIRMED (brackets gestures) |
| surface → EC | `01` | Knob press/release (1 then 0), during the "reset" tries | HYPOTHESIS: knob push = reset to default |
| surface → EC | `08` | Button under knob N, press/release | CONFIRMED (select buttons, knobs 2–6) |
| surface → EC | `09`, grp `06` | Toggle 1/0 ×2 before the select presses | unknown |
| EC → surface | `64` | **Knob position, absolute 0..999** (clamped), per knob | CONFIRMED (all 8 knobs swept 0↔999) |
| EC → surface | `08` / `cc` | On/off state for knobs 2 and 4 (Freq⇄Q switch lamp) | CONFIRMED |

Additional kinds from E9:

| Direction | kind / grp | Meaning | Status |
|-----------|-----------|---------|--------|
| surface → EC | `01` / `01`, idx N | **Page button** N (labels from `8e 67 01 N`: 0 Inserts, 1 Input, 2 **Dynamics**, 3 **EQ**, 4 Sends, 5 Pan, 6 Group, 7 Mix, 8 HEAT). EuControl re-labels the 8 knobs right away | CONFIRMED (E9: idx 2 → knobs relabelled C/X Dynamics at +0 ms; idx 4 → Sends) |
| surface → EC | `01` / `00`, knob N | Knob push → **reset to default** where the page supports it | CONFIRMED (E9: threshold reset to +10 dB at 11:46:29–30). E10: four pushes on a send level had **no effect** (user confirms) |
| surface → EC | `09` / `00`, knob N | Per-knob "In" button. On the Sends page = **send enable/disable** | CONFIRMED (E10: 11:48:18.12 and 19.57, matching the narrated disable/enable). No effect on bx_console Dynamics (E9) |
| surface → EC | `08` / `00`, knob N | Per-knob "Select" button (in E7 this toggled Freq⇄Q) | CONFIRMED |
| surface → EC | `0a`, `0b`, `06` | Sent around page changes | unknown |

Dynamics page labels for bx_console (E9, `8e 67 00 0..7`): C Release Time, C Attack Time, C Ratio, C Threshold, X Release Time, X Attack Time, X Ratio, X Threshold. Value text (`8e 66`): `0.40 s`…`4.00 s`, `Off`/`On`, `5.0:1`…, `+10.0 dB`…`-20 dB`, `0 dB`/`-30 dB` (two-state), `-60.0 dB`…`+10.0 dB`. Switch-type parameters (attack Off/On, X ratio) use the same knob messages; the value text shows the discrete states.

**Design consequence:** a surface has **one 8-knob page active at a time** (EQ *or* Dynamics), while the D-Command's EQ and DYN sections are both live. The user reports that EuControl allows **only one Avid Control** at a time (not tested here), which rules out two surfaces. Plan: **switch pages on knob touch**. D-Command EQ/DYN encoders are touch-sensitive (touch record precedes the deltas), and EuControl relabels within the same ms of a page-button press (E9).

## Object ids are per connection (Phase 4)

Object ids are **assigned per connection**. The iPad sessions E1–E11 used 1–24; the bridge's connections and a fresh
iPad connect with a 29-track session used 25–53, with track 1 = object 27. EuControl labels each object's track number
as `0x86` text **param 30**, so the bridge builds track→object from that (`Surface.track_objects`). CONFIRMED
(bridge run 7: fader commands to the object labelled "1" were echoed as param 9 and moved PT track 1; the user
confirmed D-Command fader 1 → PT and PT → motor).

## Track list, inserts, deletes, inactive tracks (P1, P2, bridge dump 66)

| Event | What EuControl sends | Status |
|-------|----------------------|--------|
| Track list | `84 01 00 01 [u32 len] [u32 n] [u32 n] [u32 4n] [n × u32 object]`, the full set of track objects, re-sent whenever it changes (15 of 15 seen share this layout) | CONFIRMED |
| New track | fresh object id; every track's param 30 re-sent (shifted ones renumbered), list with n+1, then names etc. for all tracks | CONFIRMED (P1 new_track, 0x21 at 17) |
| Track moved / inserted | param 30 re-sent for each shifted object; ids unchanged | CONFIRMED (dump 66) |
| Delete | `83 00 07 00 [obj] 00000000`, `83 00 0b 00 [obj] 00000000`, renumbering of the tracks below, list without the object | CONFIRMED (P1, P2) |
| Make Inactive | same as delete: the `83` pair and the object leaves the list | CONFIRMED (P2) |
| Make Active | the track returns under a **new** object id (0x22 → 0x23) | CONFIRMED (P2) |
| Folder open/closed | param **80** on the folder track: state 1 open / 0 closed; the surface taps it (`82 … [folder] 00000050 00000001`) to toggle | CONFIRMED (I2: PT close 11:37:31; iPad open 11:37:58, close 11:38:05) |
| Closed folder's members | their param 30 becomes **empty** text, tracks below renumber up; members also change p81 2 → 3 and p31 0 → 1 (meaning HYPOTHESIS: hidden/in closed folder). They stay in the track list. Opening restores the numbers | CONFIRMED (I2) |
| p81 on every track | **1** top-level, **2** member of an open folder, **3** member of a closed folder. A folder's members are the tracks right after it with p81 ≠ 1 (not "tracks that carry p81": every track does) | CONFIRMED (2026-12-01 dump74: Audio 1–24, folder, Aux, Master, VCA, MIDI, Inst = 1; folder members = 3 while closed) |
| p62 | 2 on the folder and its two stereo members, 1 on most tracks, 0 on two objects; HYPOTHESIS: channel width (stereo = 2) | HYPOTHESIS |
| Rename from the surface | the surface sends `86 00 00 04 [obj] 00000008 [len] [strlen] [name]` (track name text, param 8) | CONFIRMED shape (I2 11:37:19.8, user renamed the folder on the iPad) |
| `83 00 [p] 00 [obj] [u32]` | per-object state; p 07 went 0 → 1 for the new track and to 0 at delete/inactive, p 0b to 0 | shape CONFIRMED, meaning HYPOTHESIS |

The bridge treats the list as the truth for which tracks exist (`Surface.keep_tracks`): deleting the last track
renumbers nothing, so only the list shows it is gone.

Stereo right pan from the surface (I2): **param 47** = absolute position 0..999 (as 44 for the left/mono pan), with
**param 49** = right-pan touch 1/0 around each gesture (as 46 for the left). CONFIRMED (11:36:51–11:37:09: center ≈ 500,
hard right 999, hard left ≈ 101).

## Track subscription (E11, `ipadctl__batchB__transport_rec_auto_eq_in_bypass_hpf_lpf.pcap`)

| Message | Meaning | Status |
|---------|---------|--------|
| `82 [xx 01 54] [obj] 00000002 00000000` | Surface subscribes a track object. Sent once or twice per object (58 sends for objects 54–82) right after EuControl announces track numbers (`86` param 30). EuControl starts that track's full state (names, fader, mute/solo, meters) 1 ms later | CONFIRMED (15:04:21.793 sends → 15:04:21.794 first fader/name). Flags byte 1 varies (`7c`, `99`, `9a`); meaning unknown |

| `82 000000 [obj] 00000003 00000001` | Surface enables that track's meters (`9a 01` records). The iPad sends it to every track object about 120 ms after subscribing | CONFIRMED (bridge run 39 without it: meters for 2 of 29 tracks; run 40 with it: all 29) |

Replaying a recorded subscription names the recording's object ids. They matched the live session only until Pro Tools restarted and renumbered its tracks (25–53 → 54–82), after which EuControl sent changes only. CONFIRMED (bridge runs 32–35).

## Batch B surface → EuControl commands (E11, narrated 15:09–15:13)

| Action | Message | Status |
|--------|---------|--------|
| Play | `00 06 01 00 00000001` | CONFIRMED (15:09:13.9) |
| Stop | `00 06 02 00 00000001` | CONFIRMED (15:09:17.9) |
| Loop button | `00 06 06 00 00000001`, one per press | CONFIRMED that the loop presses send it (15:09:22–30). EuControl's state `00 06 06 01 [0/1]` follows Options > Loop Playback (P2, both toggles), so 06 = **Loop Playback** CONFIRMED |
| Record button | `00 06 00 00 00000001`, one per press; EuControl's state `00 06 00 01 [0/1]` alternates about every 0.27–0.5 s while armed (EuControl does the flashing) | CONFIRMED (`ipadctl_2026-12-01.pcap`, press 12:50:05.603) |
| Go to Start (RTZ) | `00 06 05 00 00000001`, one per press, no state reply | CONFIRMED (iPad 12:50:21 ×2, user: "go to start") |
| Record enable (track) | `82 000002 [obj] 0000000f 00000001` (tap) | CONFIRMED (obj 0x37 = track 2, 15:09:42 and 15:09:47) |
| Input monitor | `82 000003 [obj] 00000013 00000001` (tap) | CONFIRMED (15:09:49 on, 15:09:52 off) |
| Automation mode | `82 110110 [obj] 00000014 [mode]`: Off 0x00, Read 0x01, Touch 0x02, Latch 0x04, Touch/Latch 0x08, Write 0x0c, Trim bit 0x20 (Read+Trim 0x21) | CONFIRMED order (15:10:03–15:10:22). The first send used flags `000110`; Write = 0x0c by sequence position only |
| Page buttons | `8d 01 01 [page]` push/release: 0 Inserts, 2 Dynamics, 3 EQ | CONFIRMED (15:11:24, 15:12:27, 15:10:49) |
| Plug-in page 2 | `8d 06 00 00 ... 00000001` | HYPOTHESIS (15:12:00, then HPF/LPF knobs); value 0 = page 1 |
| EQ band In | `8d 09 00 [knob] ...` press 1 / release 0, knob = the band's top knob slot: 1 LF, 3 LMF, 5 HMF, 7 HF | CONFIRMED (15:10:53–15:10:58, user saw each band toggle) |
| Whole EQ / Dynamics section In | `8d 09 06 00 ...` press/release (title row) | CONFIRMED on EQ (15:11:13–22, user: bypasses the EQ section, not the plug-in) and Dynamics (15:12:35–47) |
| Insert bypass | Inserts page, `8d 09 00 [slot] ...` press/release | CONFIRMED for slot 1 (15:11:28–31, user: bypasses the whole plug-in) |
| HPF/LPF (page 2) | Knob touch/value `8d 00/02 00 [slot]`, In `8d 09 00 [slot]` | CONFIRMED that these knobs move HPF/LPF freq/slope (15:12:05–21); slot → parameter map not resolved |
| Unknown | `82 000000 [obj 0x3e/0x3f] 00000007 0/1`, `82 000030 [0x38] 00000057 1/0` | unknown |

Batch C (iPad, `captures/ipadctl__batchC__rew_ff_hold_eq_shape_2026-11-16.pcap`, narrated 16:35–16:38):

| Action | Message | Status |
|--------|---------|--------|
| Rewind (hold) | `00 06 04 00 00000001` on press, `… 00000000` on release | CONFIRMED (16:35:35–16:35:44) |
| Fast Forward (hold) | `00 06 03 00 00000001` / `… 00000000` | CONFIRMED (16:35:49 → 16:35:51) |
| EQ band shape (LF, HF) | `8d 09 00 [freq slot]` press/release, i.e. the In tap under the band's Freq slot (LF slot 0, HF slot 6) | CONFIRMED (16:37:14–26, 16:37:27–32); `8d 09 00 04` (HMF) toggled HMF's mode, meaning not checked |
| Plug-in window | No command: EuControl opens the window with the EQ/Dynamics channel page and closes it on Inserts | user observation |

Soft-key grid paging (S2, 24-key 4×6 grid = bank `02`, keys `00`–`17` row by row):

| Direction | Message | Meaning | Status |
|-----------|---------|---------|--------|
| surface → EC | `00 13 a2 00 [u32 page]` | Select grid page (0-based) after a navigation key press (`00 02 00 00 1/0` "MENU" → page 5; `00 02 17 …` → page 0) | CONFIRMED shape (S2 11:12:36, 11:12:38); whether the surface or EuControl decides the target page is open: the iPad sent it 20 ms after the press |
| EC → surface | `00 02 1f 00 00000096`, `00 02 1b 00 [page]`, `00 02 1a 00 [page]` | Page count (150) and the current page | CONFIRMED (S2) |
| EC → surface | `8f 02 [key] [field] [u32 page] 00000000 … [u32 len @20] [u32 strlen @24] [text @28]` | Grid key text for that page: field `00` label ("MENU", "CLIP\r\nGAIN", "FILE", "Cancel", "OK", "HOME"…), `01` icon name (`PT10_-_WIN_View_Clip_List_gif`), `03` font ("Arial Bold") | CONFIRMED (S2; the bridge's connection receives these too: 18,938 in dump 66) |
| EC → surface | `90 02 [key] …` (52 B) | Per-key record sent with each page; HYPOTHESIS: key state/colour (the grid's lights) | HYPOTHESIS |
| surface → EC | `88 [id 3B] [u32 len] 00000002 [u32 page] [u32 slot] [u32 strlen] [icon name]` | After each page change the surface registers the page's 24 slots with the icon names EuControl just sent (empty name for blank keys) | CONFIRMED shape (S2); HYPOTHESIS: required before presses on that page work |

Page 1 (index 0) of the user's layout is a category menu (MENU, TRANS, VIEW, … USER PAGES, Mix/Edit Window Toggle);
page 6 (index 5) holds the menu-bar commands (PRO TOOLS, FILE, EDIT, … Cancel, OK, HOME).

Soft keys (`captures/ipadctl__softkeys__save_loop_memloc_2026-11-16.pcap`, Wi-Fi, narrated 21:04–21:06):

| Direction | Message | Meaning | Status |
|-----------|---------|---------|--------|
| surface → EC | `00 [bank] [key] 00 00000001`, then `… 00000000` | Soft key press / release. Bank `02` = user command soft keys (Save `01` at 21:04:15, Loop Play `0e` ×4 at 21:04:29–38, Loop Record `0f` ×2, `17` at 21:04:54); bank `03` = Memory Locations (`00`–`04` = 1–5 at 21:05:27–28) | CONFIRMED |
| EC → surface | `00 [bank] [key] 09 [0/1]` | Key highlight following press/release (Memory Location keys) | CONFIRMED shape |
| EC → surface | `00 [bank] [key] 06/07 [0/1]` | Sent with each press; HYPOTHESIS: key assigned/enabled flags | HYPOTHESIS |
| EC → surface | `80 [bank] [key] [field] [u32 len] [u32 strlen] [text]` | Soft key label text: "Marker 1 Is This" on bank 03 key 00 right after the marker was named (21:05:51) | CONFIRMED for one label; `field` meaning (00 label, 01/03 others) HYPOTHESIS |
| EC → surface | `00 02 1a 00 1`, `00 02 1b 00 1` | Sent at the Save press while the Save soft key's "unsaved" light went off | unknown: which record drives the light is not resolved |
| EC → surface | `00 [bank] [key] 07 [0/1]` | Soft key **light, inverted: 0 = lit, 1 = off**. iPad Save key (`03/0b`, label "Save"): 0 while the session is unsaved (user: lit), 1 after the confirmed save (user: off); Cancel (`03/0a`) 0 (lit) while the save awaits confirmation, 1 after it. Menu Save and the next edit flip Save the same way (P2) | CONFIRMED (S1, user observation 11:05–11:07) |
| EC → surface | `00 [bank] [key] 09 [0/1]` | Press highlight (S1: one 1/0 pulse per tap on Save) | CONFIRMED |
| EC → surface | `00 [bank] [key] 05 [u32]`, `… 06 1` | Key colour (Save `ff3333a6`, Cancel `ff1390df`) and HYPOTHESIS: key present/enabled | HYPOTHESIS |
| — | bank `03` | **The soft-key page currently shown**, not a fixed set: the bridge's connection sees Memory Locations there (`<Mem Loc 1>`…, `Home`, page keys; dump 66), the iPad a page with Save at `03/0b` and Cancel at `03/0a` (S1). Save requires two taps (confirm); Cancel appears after the first | CONFIRMED |
| surface → EC | `88 [id] … [type 2] … [icon name]` | Soft key page registration with icon names (`PT10_-_NAV_Arrow…`, `DOC_Save_3_gif`) | HYPOTHESIS |

EuControl → surface counter text: `80 14 01 ... "1:06.313"` (min:sec) and `80 14 00 ... "38| 2| 262"` (bars|beats|ticks) while playing. CONFIRMED shape (bridge dump 34); which counter mode is which sub is HYPOTHESIS.

## Channel coverage (E1–E10)

EuControl publishes `0x82` state for **objects 1..24** (all 24 tracks of the session) on ~40 params (incl. 9 fader, 13 mute, 14 solo, 18 select, 44/65 pan), sends meters for channels 1..24, and a `0x95` list of 24 entries. CONFIRMED. A surface **commands any object 1..24 directly**, with no 8-channel bank. CONFIRMED (E11: the iPad fader for track 17 was sent as obj 17 param 9, 294 msgs 0→1023→739, plus touch param 12; EuControl echoed obj 17 and settled it at 750). One emulated Avid Control covers all 24 D-Command faders.

`ctx` is `f8 8d 98` from the iPad and `00 00 00` from EuControl. HYPOTHESIS: a surface-side handle that EuControl ignores.

Labels and readouts arrive as **`0x8e`** text (`8e [sub] [grp] [idx] …`, strlen@20, text@24):

| sub / grp | Content (E7) |
|-----------|--------------|
| `67` / `00`, idx 0–7 | Knob names: Lo Freq, Lo Gain, Lo Mid Freq ⇄ **Lo Mid Q**, Lo Mid Gain, Hi Mid Freq ⇄ Hi Mid Q, Hi Mid Gain, Hi Freq, Hi Gain |
| `66` / `00`, idx 0–7 | Value text: `200.0 Hz`…`450.0 Hz`, `-0.2 dB`…`+15.0 dB`, `1.0k Hz`, `16.0k Hz` |
| `67` / `01`, idx 0–8 | Page/section buttons: Inserts, Input, Dynamics, EQ, Sends, Pan, Group, Mix, HEAT |
| `67` / `06`, idx 3 | Plugin name: `bx_console SSL 4000 E` |

Sends page (E10, page idx 4): knob N = send letter a–h of the focused track; name `8e 67 00 N` = `"a BAND.L"` (letter +
destination; unassigned sends show the letter only), value `8e 66 00 N` = `"   --   "` (−∞) or `"-24.4 dB"`; title
`8e 67 06 04` = "Sends". CONFIRMED (E10 11:48:10–24). Page idx 0 = **Inserts**, see below (I1). No page *count* is sent while paging a plug-in (I1 11:30:11–25): per knob
slot EuControl sends `8d 72 00 N` (1, 2 or 5; HYPOTHESIS: control type) and `8d 6e 00 N` (1 = slot used, 0 = empty, so
a page with empty slots is the last); `8d 6c 00 00` = 1 on the slot list, 0 inside a plug-in.

Sends page with real assignments (S2): knobs show exactly sends **a–h** (no i/j seen with all 10 assigned in PT);
names follow assignment live (`a PRINT`, `b @M One L`, `c Vocal Slap` … `h BAND`), values `  0.0 dB`, ` -6.0 dB`, a
newly assigned send shows `   --   ` then `  0.0 dB`. Config mode (knob Select `8d 08`): knob 0 = "output", knob 1 =
"bus", turning scrolls the destination list (value text = candidate name); In (`8d 09`) commits. CONFIRMED (S2
11:13:30–11:14:46).

Inserts page (I1, page idx 0; all on the shared knob page, ctx `f88d98`):

| Direction | Message | Meaning | Status |
|-----------|---------|---------|--------|
| EC → surface | `8e 67 00 N` = `"a EQ3 7-Band"` … `"h Time Adjuster"`; title `8e 67 06 00` = "Inserts" | Knob N = insert slot a–h and its plug-in (8 of the 10 slots) | CONFIRMED (11:30:05) |
| surface → EC | `8d 01 00 [slot] 1/0` (knob push, bracketed by touch `8d 00`) | Open that slot's plug-in: knobs become its parameters, title `8e 67 06 [slot]` = plug-in name | CONFIRMED (slot 0 → EQ3 at 11:30:11, slot 5 → IVORY5 at 11:30:21) |
| EC → surface | `8e 67 00 N` = parameter names, 8 per page | e.g. EQ3: "High Band Freq", "High Band Gain", … ; IVORY5: "Lo_gain", "MidLo_gain", "MidHi_gain", "Hi_gain", "Input_Trim", "Output", "Lo_Q", "MidLo_Q" / … / "Pre", "Lo", … "Master Bypass" | CONFIRMED |
| surface → EC | `8d 06 00 00 [page]` | Parameter page of the open plug-in (EQ3 0–1, IVORY5 0–2); also sent with 0 around every page change | CONFIRMED (11:30:13–15, 11:30:22–24) |
| surface → EC | `8d 06 00 00 [page]` on EuControl's **EQ page** | Steps the focused EQ plug-in's parameter pages too (EQuilibrium: 0 = Lo/Mid/Hi freq+gain, 1 = HPF/Mid/LPF, 2 = slopes) | CONFIRMED (L1 2026-11-18 14:01, Swift live probe) |
| surface → EC | `8d 06` past the last page | Shows page 0 again (pages 3–6 of a 3-page EQuilibrium all showed page 0); no page count is ever sent, so count by stepping until page 0's labels return | CONFIRMED (L1 14:01:16–19) |
| surface → EC | Inserts page: touch 1, push 1/0, touch 0 on a slot; then `8d 06` pages; `8d 03` back | Reads every parameter of each insert: AIR Enhancer 6, EQuilibrium 156 (20 pages), Compassion 30, RBass 4, COFFEEPREZL 6, IVORY5 22, Trim 4, Time Adjuster 2 | CONFIRMED (L1 14:05–14:06, `Sections.readParameters`) |
| surface → EC | knob Select (`8d 08 00 [slot]`) on an EQ-page Freq slot | Flips it to that band's Q and back, on all four bands of EQuilibrium (`Lo Freq` ↔ `Lo Q`, … `Hi Freq` ↔ `Hi Q`); Gain slots do not flip | CONFIRMED (L1 14:13:21–28) |
| surface → EC | the EQ / Dynamics page button again (`8d 01 01 [page]`) | Does **not** cycle to another plug-in (EQuilibrium / Compassion stayed, with IVORY5 and AIR Enhancer also on the track) | CONFIRMED (L1 14:27:47–49) |
| EC → surface | Mix page (`8d 01 01 07`) with a **VCA** focused | Knob names = the tracks the VCA controls (`Audio 17` … `Audio 20`, values = their levels); with an audio track focused: its output (`Apogee Stereo DAC`) | CONFIRMED (L1 16:42:16; user: Audio 17–20 in VCA 1 Grp on VCA 1) |
| EC → surface | param 29 | Group colour of the track's group (ARGB); `0xff6c6c6c` = in no group. Audio 17–20 (VCA 1 Grp) = `0xff14475f` | CONFIRMED (L1 16:37, user) |
| EC → surface | Group page (`8d 01 01 06`) | The session's groups: `!: <ALL>`, `a: VCA 1 Grp` (same with any track focused) | CONFIRMED (L1 16:38) |
| surface → EC | showing a knob page (`8d 01 01 [page]`) | Resets that page to parameter page 0 (EQ page 1 → Dynamics → EQ showed page 0) | CONFIRMED (L1 14:02:07–08) |
| surface → EC | `8d 03 00 00 1/0` | Back from the plug-in to the slot list | CONFIRMED (11:30:17.9, 29.9) |
| surface → EC | `8d 02 00 N [value]` | Parameter knob gesture, absolute 0..999 as on the EQ page | CONFIRMED (11:30:25–28) |
| surface → EC | `8d 07 00 00 1/0` | Config mode on/off | CONFIRMED (11:30:33, 48.1) |
| config | push slot (`8d 01 00 0`) → knobs "no insert" / "plugin"; push "plugin" → categories (EQ, Dynamics, Pitch Shift, Reverb, Delay, Modulation, Harmonic, Noise Reduction); push a category → its plug-ins (8 per page); push one, then In (`8d 09 00 [knob]`) → loaded into the slot | Plug-in browser and swap | CONFIRMED (11:30:35–48: slot a EQ3 7-Band → AIR Enhancer) |

**Bridge implication:** keep each knob's current position from `8d kind 64`, add the D-Command encoder delta (`0x40 ± n`, scaled), and send the result as `8d kind 02`. Sends page: knob label `8e 67 00 N` = `"a BAND.L"` (send letter + destination bus), value `"   --   "` = −∞. The rings come from `8d kind 64` (0..999), and the 6-character displays from the `8e` name/value text.

## Leads (not evidence)

- Records like `00 13 xx 00 00 00 00 vv` and `00 12 02 nn 00 00 00 00` dominate the state stream. HYPOTHESIS: fixed 8-byte control records. Framing is not yet determined.
- S1 (a D-Command capture) shows the host querying mDNS for `_ProToolsClient._tcp.local.` and `_pace-licensed._tcp.local.`. Those are Pro Tools / licensing services, unrelated to EUCON.
