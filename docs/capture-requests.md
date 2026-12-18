# Capture requests

Open requests, most valuable first. Naming: `captures/README.md`. Before each action, say (or write in a sidecar
`.txt`) the **wall-clock time to the second**, then leave about 3 s of quiet. One action per time stamp; say which
strip/slot/track it was.

## N0. Per-strip knob sets (blocks native Flip and strip-encoder Sends/Inserts)

The iPad app has no per-strip Sends/Inserts knob mode (user, 2026-11-18); an Avid S1 does. In order of preference:
1. Record an S1 (borrowed/demo) for ~10 min: strip knobs Pan → Sends A → Sends B → Inserts, turn one send, mute it,
   bypass an insert from the strip.
2. Experiment with EuControl pointed at the bridge: the iPad registers 12 knob slots (`88` type 3) besides its 24 fader
   slots (`docs/handshake-synthesis.md`); register knob slots from the bridge and record what EuControl sends.
   Results stay HYPOTHESIS until verified on the console.
3. Fallback without new data: visit each track's Sends channel page (decoded, E10/S2) to read and set its sends; slow
   and visible in EuControl.

## N1. iPad: End

Stop the bridge, open the iPad app, point EuControl at the iPad. Capture with
`tcpdump -i en11 -U -w captures/ipadctl__transport_end.pcap host IPAD_IP` and press **End** (Go to End) once.

## N2. Console switch test mode (`docs/dcommand-switch-map.md`, "Doubts")

Enter the console's switch test mode and read `rgn`/`id` for each press (decimal = wire `a`/`b`). Narrate as
"HH:MM:SS, <switch label>, rgn N id N". Expected values in brackets.

1. Global upper panel, Auto Write To: Start, All, Current, End, AllEnab (rgn 16, ids 26–30), and the printed labels.
2. Both Flip switches (rgn 16 id 4, id 5); SW Mode (rgn 16 id 16).
3. Transport row 1: Machine and Transport = (ids 27 / 28, order unknown); Master Record (rgn 24 id 19?).
4. EQ section: Rs (rgn 26 id 14); EQ / DYN Page (rgn 26 id 67, rgn 27 id 30).
5. Soft keys: Utility (rgn 31 id 19), Trk Size Up (id 22), Func 2 (id 25 or 26).
6. Custom Faders: Map (rgn 16 id 53 row-wise, 55 column-wise); Assign Outputs (rgn 16 id 13 or 14).
7. Zoom/Navigate ▼ (rgn 25 id 5).
8. Escape (rgn 16 id 44) and Set to Default (rgn 16 id 33).
9. Channel-strip mode block, one strip: Sends (id 34), Inserts, Pan, Pg Up, Byp/Spill, encoder 1 Sel and B/M/P.

## N3. Mono pan from the console (bridge running)

On a **mono** track's strip, turn the **lower** knob: hard L, hard R, center (3 time stamps), watching PT's pan
readout. Note whether PT follows, the direction, and whether the ring/display tracks it. Run with
`--dump captures/run/dumpN.bin`.

## N4. EQ encoder delta (R7)

On a track with an EQ plug-in, touch one EQ knob and turn it very slowly clockwise for 10 s without letting go, then
counter-clockwise (two captures: `dcmd__eq_encoder_freq_band1__cw_slow_10s.pcapng`, `…__ccw_slow_10s.pcapng`). Note
the displayed value before and after. Confirms the `0x40 ± n` delta (`docs/protocol-dcommand.md`), steps per detent,
and whether Pro Tools accelerates.
