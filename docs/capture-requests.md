# Capture requests

Ordered by priority. Name each file exactly as shown and drop it in `captures/`.
General settings: full snaplen, no capture filter unless one is given. Note the wall-clock
time of each physical action (power on, app launch, touch) in a sidecar `<same-name>.txt`
so I can line events up with the timeline.

| # | Status | File | Exact action | Resolves |
|---|--------|------|--------------|----------|
| R10 | **DONE via iPad (E1)**; hardware still wanted | `artistctl__eucontrol_launch__surface_powered_first.pcapng` | EuControl quit. Artist Control powered and idle >30 s. Start capture, launch EuControl, wait until the surface shows the Pro Tools layout (or 30 s), stop. | Phase 1 gate: EUCON transport, discovery, plaintext?, auth? |
| R11 | **DONE via iPad (E2)** | `artistctl__eucontrol_launch__surface_powered_first_run2.pcapng` | Power-cycle the Artist Control, quit EuControl, then repeat R10 exactly. | Compares two handshakes. Fields that differ between otherwise identical runs are candidate nonces or challenges. |
| R0 | **OPEN, question** | none | Tell me what happened during `site-capture-1.pcap` (S1): was it a Pro Tools launch? Any button presses around t≈6 s (≈10:07:19 wall clock)? | Labels S1, so its HYPOTHESIS entries can be confirmed or dropped. |
| R7 | OPEN | `dcmd__eq_encoder_freq_band1__cw_slow_10s.pcapng` and `…__ccw_slow_10s.pcapng` | Select a track that has the S2 channel-strip plugin. Touch one EQ encoder and turn it very slowly clockwise (then, in the second file, counter-clockwise) for 10 s, without letting go. Note the displayed value before and after. | Is the value really a signed delta offset by 0x40? Steps per detent/revolution, and whether Pro Tools accelerates. |
| R8 | OPEN | `dcmd__transport_play__press_release.pcapng` and `dcmd__transport_stop__press_release.pcapng` | Press Play once, then (separate capture) Stop once. | Whether `18 05` / `18 06` are Play/Stop; the 7-segment counter format. |
| R1 | OPEN | `dcmd__coldboot_handshake__pt_launch.pcapng` | PT quit, console off. Start capture, power on console, wait 30 s, launch PT, wait until the Dashboard appears on the console, stop. | Bind sequence (B0/E1/E2/E3), whether the host must probe first, pre-session SysEx. |
| R2 | OPEN | `dcmd__idle_session__no_touch_60s.pcapng` | Session open with ≥16 tracks, transport stopped, no touch, 60 s. | Keepalives / periodic traffic. Also the **diff baseline** for R3 to R6. |
| R2b | OPEN | `dcmd__pt_quit__session_open.pcapng` | From the R2 state, start capture, quit PT, wait 30 s, stop. | Teardown, and how units signal that the session ended. |
| R3 | OPEN | `dcmd__fader1_touch_move_release__slow_full_travel.pcapng` | Main unit, strip 1: touch, hold 2 s at the bottom, move slowly to the top (~5 s), hold 2 s, release. | Touch and position events, position encoding/width. |
| R3v | OPEN | `dcmd__fader1_set__pct000.pcapng`, `…__pct050.pcapng`, `…__pct100.pcapng` | In PT, set track 1 volume with the mouse to −∞, then to about the mid-travel mark, then to +12 dB, one capture each. Don't touch the console. | Motor-fader command encoding (host→unit). Run `diff.py --values`. |
| R4 | OPEN | `dcmd__strip1_mute_press_release.pcapng` and `dcmd__strip1_select_press_release.pcapng` | On the main unit's leftmost strip, press and release Mute once; separately, press Select once. | Per-strip switch addressing (is `0x43` Select?), and which addr_a the main unit's strips use. |
| R5 | OPEN | `dcmd__track1_rename__abcdef.pcapng` | In PT (mouse only), rename track 1 to `ABCDEF`. | Display cell addressing (kind 0x05), using a known string. |
| R6 | OPEN | `dcmd__meters__track1_tone_m20dbfs.pcapng` | Track 1 plays a −20 dBFS sine for 10 s; all other tracks silent. | Meter transport (type 0x02?) and scaling. |

Live-captured (interactive, see README): R1 (S3), R2 (S4), R2b (S13), R3 (S5, S7), R4 (S8), R6 (S9–S12), E1/E2 (iPad).

Received:
- S1 `site-capture-1.pcap`: unlabeled (R0 open).
- S2 `site-capture-2.pcap`: new session, 12 tracks, plugin, EQ/COMP. Gave strong hypotheses for the encoder, switch, LED, ring, and text formats.
