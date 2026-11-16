# EUCON protocol notes

Status tags follow docs/protocol-dcommand.md (CONFIRMED with a cited capture, or HYPOTHESIS).

## Sources

| ID | File | Notes |
|----|------|-------|
| E1 | `captures/ipadctl__app_launch_connect__pt_quit.pcap` | Avid Control app (iPad, 192.0.2.124) launched and connected to EuControl 2026.4.0.23 on the Mac. PT quit. Captured live on en0 + en11 (iPad MAC + all mDNS). An older app connection (Mac:52923 → iPad:50678, SYN not captured) was still alive at the start. |
| E2 | `captures/ipadctl__app_launch_connect__pt_quit__run2.pcap` | Same as E1, repeated after closing the app (new connection Mac:53273 → iPad:50691). Used to diff the handshake. |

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

## Leads (not evidence)

- Records like `00 13 xx 00 00 00 00 vv` and `00 12 02 nn 00 00 00 00` dominate the state stream. HYPOTHESIS: fixed 8-byte control records. Framing is not yet determined.
- S1 (a D-Command capture) shows the host querying mDNS for `_ProToolsClient._tcp.local.` and `_pace-licensed._tcp.local.`. Those are Pro Tools / licensing services, unrelated to EUCON.
