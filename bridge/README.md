# bridge/

**Status (2026-11-16):** user-verified on hardware. `python -m bridge` (built handshake; `--capture <pcap>` replays an iPad one):
faders both ways (dB-matched taper, no snap-back, Option-touch reset), track names on the bottom scribble cell,
mute/solo/select both ways (multi-select via EUCON param 18; solo-implied mutes blink in software), recovery from
unit drop-outs, Pro Tools focus changes and restarts.

Known gaps: the surface handshake is replayed from a local capture (user actions and the `23` goodbye are stripped);
initial fader positions arrive only after EuControl's first re-sync; no meters, knobs or EQ/DYN yet.

## Direction (from the user, 2026-11-16)

- **Emulate an Avid Control surface, not Artist Mix/Control.** Avid Control (iPad app) already exposes plugin control, mapped EQ/Dyn, sends, metering and user soft keys over EUCON, and it is the device type we have captured. EUCON for this device is plaintext with no challenge/response; enrollment is the one-time "Add" in EuControl (see docs/protocol-eucon.md).
- **Bit-for-bit D-Command behavior is not a goal.** A **GUI app for user assignment of controls** is wanted.
- **Must-have:** the dedicated D-Command **EQ and DYN sections** working as plugin control.
- **Idea:** on mono tracks, drive the strip's second meter with **gain reduction** (as in D-Command focus-channel mode). EuControl delivers per-channel GR (docs/protocol-eucon.md, record `10 03`), and the right meter column is driven by slot bytes 8–15 (CONFIRMED on hardware). Render GR top-down from bit 30.
- **Constraint:** Pro Tools runs either the D-Command or EUCON, not both. The bridge replaces the D-Command connection entirely.
- **Constraint (user-reported):** EuControl accepts only one Avid Control at a time. Only other EUCON hardware on hand: a Euphonix Artist Control (4 faders); no Artist Mix or S1. EQ and DYN share one 8-knob page, so the bridge **switches pages on D-Command knob touch**.
- **24 channels:** one emulated Avid Control addresses all 24 tracks directly (object N = track N, CONFIRMED in E11). No Artist Mix emulation is needed.
- **Verification rig:** Logitech C270 (ffmpeg avfoundation device 0, 1280×720 nv12, skip about 25 frames for auto-exposure), currently framing the meter bridge of the first ~6 strips.

## Planned module layout

| Module | Phase | Responsibility |
|--------|-------|----------------|
| `l2io.py` | 3 | Raw Ethernet send/receive via BPF (`/dev/bpf*`, `access_bpf` group). No kexts. |
| `dcmd/codec.py` | 3 | D-Command header + record encode/decode, checksum. |
| `dcmd/session.py` | 3 | Claim (0xE2), 30 s keepalive, release (0xE3), seq/ack, retransmit. |
| `dcmd/surface.py` | 3 | Typed console model: faders, touch, switches, LEDs, encoders, rings, displays, meters. |
| `eucon/…` | 4 | Bonjour `_EuConProxy._tcp` advertisement, TCP server (data + heartbeat connection), message framing, emulated Avid Control. |
| `mapping.py` + config | 5 | D-Command control → EUCON control mapping, editable from the GUI. |
| `__main__.py` | 5 | Daemon entry point. |
