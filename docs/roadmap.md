# Roadmap: features we are adding

One line per feature. Parity with the console manual lives in `docs/feature-checklist.md`; this list is what the
bridge adds or changes. Status: ✅ done · 🔨 next · ⬜ planned · ⛔ blocked (on what).

## Sync and robustness
- ✅ Strips follow Pro Tools when tracks are inserted, moved, deleted or made inactive (track list `84`)
- ✅ One renderer for every strip + full repaint every second; `tools/sync_check.py` replays recordings
- ✅ Survive a full disk / dropped EuControl connection; EuControl reconnects from scratch
- ⬜ Verify on the console: no motor twitch after fader release (EuControl echo timing)

## Banking
- ✅ Any mix of console units (prefs `units`, left to right; `bridge/hardware.py`)
- ✅ `bank_align` preference: left or right (small sessions sit next to the main unit)

## Soft keys
- ✅ Soft keys by **label** (offline-tested; press needs a live check): the bridge learns EuControl's soft keys (labels, lights) and maps a console switch to one
  by name, e.g. `"1e/05": "softkey:Save"`; the switch LED mirrors the key's light (no per-key logic)
- 🔶 Grid paging: `softkey.page.N` sends `00 13 a2 00 [page]` (Swift, HYPOTHESIS); icon registration `88` not sent —
  verify with EuControl pointed at the bridge (docs/console-test-plan.md)
- ⬜ The D-Command's own soft keys (soft key section, Func keys) assignable in the app, with their 6-char displays
  showing the assigned key's label
- ✅ (offline, Swift app) Auto-match D-Command soft keys to EuControl soft keys of the same name (labels of the grid page shown)
- ⬜ Default assignment set shipped with the app
- ⬜ Importable EuControl soft-key page with everything the defaults need on one page (needs an EuControl export file to
  learn the format)

## Sends and inserts
- ✅ (offline; verify on console) Double-click a strip's **Sends** switch: that track's sends A–H on the faders, names on the displays, Custom Fader
  LEDs lit while active; `sends_align` preference (default right); press again to return
- ⛔ Native Flip: strip encoders ↔ faders (e.g. send A on every track) — needs per-strip knob sets: the iPad app
  does not offer them, an Avid S1 does (user, 2026-11-18); paths in `docs/capture-requests.md` N0
- ⛔ Strip encoders in Sends / Inserts modes, paging through sends — same
- ⬜ Sends I–J (the Sends page shows A–H only)
- ⬜ Inserts page on a section's knobs: slot list a–h, open a plug-in's parameters (8 per page), swap plug-ins via the
  category browser — protocol decoded (I1, `docs/protocol-eucon.md`)

## Plug-ins
- ⬜ Custom plug-in maps in the GUI app: for plug-ins EuControl doesn't map to the EQ/Dynamics pages (e.g. Acustica,
  an EQ with unmapped parameters), assign the plug-in's parameters to the EQ/DYN section knobs and switches (parameter names
  and pages decoded, I1)
- 🔶 Auto-generate plug-in maps by matching parameter names to the console's EQ/Dynamics roles: matcher done and tested
  on EQ3 7-Band / IVORY5 / bx_console names (`PluginMaps.swift`); reading every insert's parameters from the
  Inserts page works live (L1: IVORY5 maps all 12 EQ knobs, Compassion all 6 DYN); a section knob EuControl has no
  parameter for on any page goes through the Inserts page to an insert whose map has it (the user's map, else autoMap):
  live, LF Q -> IVORY5 `Lo_Q`. Maps are saved in the profile (`plugin_maps`). Numbered-band EQs (EQuilibrium "Band1…") need a manual map
- 🔶 EQ/DYN Page switch steps the plug-in's parameter pages and shows "Pg n/m" (6-character display): EuControl sends no
  count, so the first press counts pages until page 0 returns; Page LED lit when there is more than one. Verified live on
  EQ (EQuilibrium, 3 pages) and DYN (Compassion, 4 pages) pages (Swift LiveTests); console switch addresses (1a/43,
  1b/1e) unverified. A touched knob whose parameter is on another page goes to that page first (live: LF Gain from page 3)
- ⬜ Per-plug-in "main control" on the strip encoder when the encoders show inserts: one chosen parameter per plug-in
  (e.g. Threshold on a compressor, Peak Reduction on an LA-2A style), with sensible defaults
- ⬜ Plug-in swap from the console (config browser: slot → category → plug-in → In), decoded (I1)

## Metering
- ✅ Stereo tracks L/R on the two columns, mono level + gain reduction, clip mirrors Pro Tools
- ✅ (offline) Stereo option: L/R with GR overlaid on the same columns (`meter_stereo: lr_gr`)
- ⬜ Stereo GR (separate L/R gain reduction), if EuControl ever reports it per side
- ✅ (offline) Compact option `meter_range: compact`: level in the 23 green segments (clip still lights), GR in the 8 yellow
- ⬜ Per-strip meter modes, peak/clip hold times (Metering page)

## GUI app (SwiftUI, `docs/gui-app-plan.md`)
- ✅ (offline) One self-contained Swift app: engine ported (`swift/`, parity with Python on the recorded session), SwiftUI app runs it in-process
- 🔶 On-screen console = mirror + simulator: the engine applies every console command to a mirror the app draws (names,
  LEDs, faders, meters, rings), and the app's Select/Solo/Mute and faders feed the bridge as console events. Live: names
  mirrored, simulated Mute muted Audio 1 in Pro Tools and back (LiveEngine test). Main-unit sections not mirrored yet
- 🔶 Console skeleton editor: units from prefs, strip templates, soft keys / session / transport with real labels; hover = action, click = inspector (EQ/DYN drawn from manual pp. 61–73; global sections still to draw)
- ✅ Per-control single press, double press, press and hold (main-unit switches, `bridge/gestures.py`)
- ✅ Strip template: strip switches programmable once for all strips, with gestures; LEDs follow the action
- ⬜ Light commands; configurable metering
- ⬜ Default profile = stock D-Command behavior + quality-of-life additions on top
- ✅ (offline, Swift) Custom fader layouts: tracks by name, blanks, pages; `layout.N` recall/toggle, `layout.store.N` (map to a hold); app page with drag and drop
- ✅ (offline, Swift) Layout pages: Bank steps through a layout longer than the surface
- 🔶 Layouts menu on the D-Command soft keys (`layout.menu`): the six Func keys recall layouts, their displays name
  them, the shown one lit; pressing the switch again pages by six, then back to soft keys
- 🔶 Auto layouts from track colours and types: "One per track colour" / "All tracks of a type" in the app; they follow
  recolouring live (params 27 / 50 from L1, HYPOTHESIS until a recolour is captured)
- ✅ Closed-folder members leave their strips (empty track number), their solo still counts for Solo Clear
- ✅ (offline) Folder open/close action `track.folder_open` (param 80, I2)
- ✅ (offline) Folder spill: double-click a folder's Select → the folder and its members at one edge (membership from
  param 81, HYPOTHESIS for nested folders); again to return. Explicit strip layouts (`Bridge.layout`) underpin it
- ✅ Stereo right pan on the lower encoder (param 47 + touch 49, I2)
- ⬜ High-end console ideas (S6, DiGiCo, RIVAGE, dLive): `docs/console-research.md` (in progress)
- ⬜ Nearly every behavior is an assignable action; simple defaults, deep customization
- ⬜ Run/stop the bridge, status, preferences (bank/sends alignment), mapping editor with learn mode
