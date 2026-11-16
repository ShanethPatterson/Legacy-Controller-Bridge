# EUCON protocol notes

Status tags follow docs/protocol-dcommand.md (CONFIRMED with a cited capture, or HYPOTHESIS).

## Sources

| ID | File | Notes |
|----|------|-------|
| E1 | `captures/ipadctl__app_launch_connect__pt_quit.pcap` | Avid Control app (iPad, 192.0.2.124) launched and connected to EuControl 2026.4.0.23 on the Mac. PT quit. Captured live on en0 + en11 (iPad MAC + all mDNS). An older app connection (Mac:52923 → iPad:50678, SYN not captured) was still alive at the start. |
| E2 | `captures/ipadctl__app_launch_connect__pt_quit__run2.pcap` | Same as E1, repeated after closing the app (new connection Mac:53273 → iPad:50691). Used to diff the handshake. |
| E3 | `captures/ipadctl__fader1_unity_to_neginf_to_plus12_to_unity__real.pcap` | PT frontmost, 24-track session. iPad fader 1: unity → −∞ → +12 → unity, three separate touches. Extracted by wall clock (11:23:20–11:23:45) from the raw live files. The labeled cut `…__pt_front.pcap` missed the move (it happened before the reset) and only holds the tail. |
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
| 1 | 3 | Surface→EuControl: `00 00 03`; EuControl→surface: `00 00 00` | CONFIRMED values. HYPOTHESIS: direction/intent flags |
| 4 | u32 BE | Object, = channel strip (1 = fader 1 / Audio1) | HYPOTHESIS (strong) |
| 8 | u32 BE | Parameter: **9 = fader**, **12 (0x0c) = fader touch** | CONFIRMED (E3) |
| 12 | u32 BE | Value | CONFIRMED (E3) |

- **Fader (param 9): 10-bit, 0..1023.** The trajectory 735 → 0 → 1023 → 747 matches the narrated unity → −∞ → +12 → unity, and the turning points line up with the touch on/off times. CONFIRMED (E3).
- **Touch (param 12)**: 1 on touch, 0 on release, three pairs at 10.36/12.47, 13.40/15.09, 15.93/17.36 s. CONFIRMED (E3). Reproduced in E4: iPad 715 → 0 → 1023 → 763, three touch pairs.
- **EuControl echoes touch** (param 12) back to the surface within ≤10 ms of each change. CONFIRMED (E4: all six transitions echoed).
- **Idle traffic (E4, t=0–17 s)**: the surface sends only the 4-byte heartbeat, while EuControl streams about 4 KB/s to the surface continuously with transport stopped. Content not yet decoded (mostly 912-byte segments). HYPOTHESIS: meters/display refresh.
- **EuControl echoes** param 9 back to the surface (663 messages, same format, flags `00 00 00`). The echo before the move was 750. HYPOTHESIS: **EUCON unity = 750** (D-Command unity = 772, so the bridge may need a taper map). Resolve: set unity exactly in PT (option-click) and read the echo.
- Other params seen from EuControl per object: 44 (value 500, HYPOTHESIS: pan center on a 0..1000 scale), 62/63/64 (per-channel, values 0/1), and object 0 param 69.

## Leads (not evidence)

- Records like `00 13 xx 00 00 00 00 vv` and `00 12 02 nn 00 00 00 00` dominate the state stream. HYPOTHESIS: fixed 8-byte control records. Framing is not yet determined.
- S1 (a D-Command capture) shows the host querying mDNS for `_ProToolsClient._tcp.local.` and `_pace-licensed._tcp.local.`. Those are Pro Tools / licensing services, unrelated to EUCON.
