# Capture requests

Ordered by priority. Name each file exactly as shown and drop it in `captures/`.
General settings: full snaplen, no capture filter unless one is given. Note the wall-clock
time of each physical action (power on, app launch, touch) in a sidecar `<same-name>.txt`
so I can line events up with the timeline.

## Next session: ordered checklist

Narrate by saying (or writing in the sidecar `.txt`) the **wall-clock time to the second** before each action, then
leave about 3 s of quiet before the next one. One action per time stamp; say which strip/slot/track it was.

### N0. Per-strip knob sets (blocks native Flip and strip-encoder Sends/Inserts)

The iPad app has no per-strip Sends/Inserts knob mode (user, 2026-11-18); an Avid S1 does. In order of preference:
1. Record an S1 (borrowed/demo) for ~10 min: strip knobs Pan → Sends A → Sends B → Inserts, turn one send, mute it.
2. Experiment with EuControl pointed at the bridge: the iPad registers 12 knob slots (`88` type 3) besides its 24 fader
   slots (`docs/handshake-synthesis.md`); register knob slots from the bridge and record what EuControl sends.
   Results stay HYPOTHESIS until verified on the console.
3. Fallback without new data: visit each track's Sends channel page (decoded, E10/S2) to read and set its sends; slow
   and visible in EuControl.

Done 2026-11-18 (no longer needed from the iPad): stereo right pan (I2), folders (I2), soft-key pages (S2), Save light
(S1), Inserts page (I1), Sends page (S2), track add/delete/inactive (P1/P2).

### N1. iPad Avid Control capture (one file)

Setup: stop the bridge (`pkill -TERM -f "\-m bridge"`), open the iPad Avid Control app, point EuControl at the
iPad (only one Avid Control at a time). PT frontmost with a session that has a mono track, a stereo track, a send on
tracks 1 and 2, a plug-in in insert slots 1 and 2 of track 1, and a folder track with two tracks inside. Capture:

```sh
tcpdump -i en11 -U -w captures/ipadctl__batchD__stereo_pan_sends_inserts_transport_folders.pcap host 192.0.2.124
```

(`192.0.2.124` is the iPad's address on 2026-11-16; check with `route -n get` that it still routes via en11.) Narrate each step:

- [ ] 0. **Per-strip knob sets (blocks encoder Sends/Inserts modes)**: in the iPad's fader view, switch the strips' knob
      set from Pan to **Sends** (send A, then B), then to **Inserts**; turn track 1's send A level, mute it, and bypass insert
      1 from the strip. Reason: in fader view EuControl streams ~40 params per track (pan 44/47, fader, mute, auto, I/O
      names…) but **no send levels, send names or insert names** (bridge dump 40), so the D-Command Sends/Inserts modes
      need whatever the iPad subscribes to for those knob sets.
- [ ] 0b. **Soft-key pages (blocks console soft keys)**: in the iPad soft key view, page through 3–4 soft-key pages
      (note each page's name), pressing one known-harmless key on each (e.g. a Memory Location). Reason: soft key presses are
      `00 [group] [key] 00 1/0`, and the iPad registers ~150 pages × 24 keys (`88 291a20 … type 2, page, slot` + icon names).
      Replaying that registration made Memory Location 1 (`00 03 00`) work from the bridge, but Loop Play (`00 02 0e`) did not,
      so group `02` most likely means "the page currently shown", which needs the iPad's page-navigation messages.
- [x] 0c. ~~EQ/DYN knobs with `--synthesized`~~: verified on the console 2026-11-17; the built handshake is the default.
- [ ] 0d. **Plug-in cycling (blocks the EQ/DYN Cycle switches `1a/02`, `1b/02`)**: put two EQs and two dynamics
      plug-ins on track 1. In the iPad's channel/plug-in view, step to the next plug-in and back, then step through the
      insert slots 1–5. Reason: the bridge's EQ/DYN pages follow whichever plug-in EuControl shows first; there is no
      known message for "next plug-in".
- [ ] 0e. **Save**: make an edit (session unsaved), wait 3 s, press the iPad's Save soft key. Reason: whether
      EuControl sends an "unsaved" state for the Save key (to light the console's Save switch `1e/05`), and what the
      press looks like on its page.
- [ ] 1. **Stereo right pan**: Pan page, stereo track; turn the **right** pan knob hard L, hard R, center (3 time stamps).
      Then the left knob hard L once, to separate the two params.
- [ ] 2. **Send level per strip**: Sends page; track 1 send A to −∞, then 0 dB; track 2 send A to −∞, then 0 dB.
- [ ] 3. **Send mute per strip**: track 1 send A mute on, off; track 2 send A mute on, off.
- [ ] 4. **Insert bypass per slot**: Inserts page, track 1; slot 1 bypass on, off; slot 2 bypass on, off.
- [ ] 5. **Transport Record**: press Record once (arms/punches), then Stop.
- [ ] 6. **RTZ** (Return to Zero / Go to Start): press once.
- [ ] 7. **End** (Go to End): press once.
- [ ] 8. **Loop Playback**: press on, off. Say what PT's Options menu shows (Loop Playback vs Loop Record), to settle
      `00 06 06`.
- [ ] 9. **Folder open/close**: on the folder track, close it, then open it.
- [ ] 10. **Folder select**: select the folder track, then a track inside it, then the folder again.

### N2. Console switch test mode (`docs/dcommand-switch-map.md`, "Doubts")

Enter the console's switch test mode and read `rgn`/`id` for each press (decimal = wire `a`/`b`). Narrate as
"HH:MM:SS, <switch label>, rgn N id N". Expected values in brackets.

- [ ] 1. Global upper panel, Auto Write To: Start, All, Current, End, AllEnab (rgn 16, ids 26–30 incl. the missing `1d` = 29),
      and note the labels as printed on the panel.
- [ ] 2. Both Flip switches (rgn 16 id 4, id 5); SW Mode (rgn 16 id 16).
- [ ] 3. Transport row 1: Machine and Transport = (ids 27 / 28, order unknown); Master Record (rgn 24 id 19?).
- [ ] 4. EQ section: Rs (rgn 26 id 14).
- [ ] 5. Soft keys: Utility (rgn 31 id 19), Trk Size Up (id 22), Func 2 (id 25 or 26).
- [ ] 6. Custom Faders: Map (rgn 16 id 53 row-wise, 55 column-wise); Assign Outputs (rgn 16 id 13 or 14).
- [ ] 7. Zoom/Navigate ▼ (rgn 25 id 5).
- [ ] 8. Channel-strip mode block, one strip: Sends (id 34), and for the encoder work ahead also Inserts, Pan, Pg Up,
      Byp/Spill, encoder 1 Sel and B/M/P (current guesses in the switch map).

### N3. Mono pan from the console (bridge running)

Restart the bridge, EuControl back on "Avid Control-4401". On a **mono** track's strip, turn the **lower** knob:
hard L, hard R, center (3 time stamps), watching PT's pan readout. Note whether PT follows, the direction, and whether the
lower ring/display tracks it. Run with `--dump captures/run/dumpN.bin` so the EUCON side can be checked.

## Earlier requests (history)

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
