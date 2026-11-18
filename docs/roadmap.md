# Roadmap: features we are adding

One line per feature. Parity with the console manual lives in `docs/feature-checklist.md`; this list is what the
bridge adds or changes. Status: ✅ done · 🔨 next · ⬜ planned · ⛔ blocked (on what).

## Sync and robustness
- ✅ Strips follow Pro Tools when tracks are inserted, moved, deleted or made inactive (track list `84`)
- ✅ One renderer for every strip + full repaint every second; `tools/sync_check.py` replays recordings
- ✅ Survive a full disk / dropped EuControl connection; EuControl reconnects from scratch
- ⬜ Verify on the console: no motor twitch after fader release (EuControl echo timing)

## Banking
- ✅ `bank_align` preference: left or right (small sessions sit next to the main unit)

## Soft keys
- 🔨 Soft keys by **label**: the bridge learns EuControl's soft keys (labels, lights) and maps a console switch to one
  by name, e.g. `"1e/05": "softkey:Save"`; the switch LED mirrors the key's light (no per-key logic)
- 🔨 Grid paging: reach a labelled key on any of EuControl's grid pages (`00 13 a2`, icon registration `88`) —
  verify with EuControl pointed at the bridge
- ⬜ The D-Command's own soft keys (soft key section, Func keys) assignable in the app, with their 6-char displays
  showing the assigned key's label
- ⬜ Auto-match D-Command soft keys to EuControl soft keys of the same name
- ⬜ Default assignment set shipped with the app
- ⬜ Importable EuControl soft-key page with everything the defaults need on one page (needs an EuControl export file to
  learn the format)

## Sends and inserts
- 🔨 Double-click a strip's **Sends** switch: that track's sends A–H on the faders, names on the displays, Custom Fader
  LEDs lit while active; `sends_align` preference (default right); press again to return
- ⛔ Native Flip: strip encoders ↔ faders (e.g. send A on every track) — needs the iPad's per-strip knob-set capture
- ⛔ Strip encoders in Sends / Inserts modes, paging through sends — same capture
- ⬜ Sends I–J (the Sends page shows A–H only)
- ⬜ Inserts page on a section's knobs (plug-in per slot, bypass) — Inserts page capture in progress:
  `captures/ipadctl__inserts_page_plugins_2026-11-18.pcap`

## Plug-ins
- ⬜ Custom plug-in maps in the GUI app: for plug-ins EuControl doesn't map to the EQ/Dynamics pages (e.g. Acustica,
  an EQ with unmapped parameters), assign the plug-in's parameters to the EQ/DYN section knobs and switches — needs the
  Inserts capture decoded
- ⬜ Auto-generate plug-in maps by matching parameter names ("mid low gain", "mid high gain", "threshold") to the
  console's EQ/Dynamics controls; the user reviews and adjusts — needs the Inserts capture decoded
- ⬜ Per-plug-in "main control" on the strip encoder when the encoders show inserts: one chosen parameter per plug-in
  (e.g. Threshold on a compressor, Peak Reduction on an LA-2A style), with sensible defaults
- ⬜ Inserts page data (slot names, per-plug-in parameter pages) being captured:
  `captures/ipadctl__inserts_page_plugins_2026-11-18.pcap` (from 11:25:04; the earlier 11:20–11:24 iPad session was not
  recorded)

## GUI app (SwiftUI, `docs/gui-app-plan.md`)
- ⬜ Nearly every behavior is an assignable action; simple defaults, deep customization
- ⬜ Run/stop the bridge, status, preferences (bank/sends alignment), mapping editor with learn mode
