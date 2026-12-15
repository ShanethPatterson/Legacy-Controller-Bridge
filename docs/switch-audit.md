# D-Command switch audit (2026-12-01)

Every main-unit and channel-strip switch from `docs/dcommand-switch-map.md`, checked against the Swift engine's defaults
(`Profile.defaultMain` / `defaultStrip`, `Sections.handles`, Channel mode) and the EuControl soft-key labels seen in
captures. Strip switches are counted once (the strip template applies to every strip).

**Classes.** BOUND = a default binding or section handler drives it today. DOABLE-SOFTKEY = an EuControl soft-key label
seen in a dump plausibly does it, via `softkey:<label>`. DOABLE-LOCAL = bridge logic over params/commands already
decoded. BLOCKED = the missing piece is named.

**Soft-key reach (read before using DOABLE-SOFTKEY).** `softkey:<label>` only finds labels EuControl is *currently*
showing: bank `03` (12 keys, one sub-page at a time) and bank `02` grid keys of the current grid page only (`Surface.swift`
drops `8f` labels for other pages). A label marked "1 step" is on bank 03's top level and works as-is; "2 steps" means
the bridge first has to show its page (grid: `00 13 a2 00 [page]`, the existing `softkey.page.N` action; bank 03: press its
category key) and then press the label. No single action does both yet: a small composite action is the one piece of
new bridge logic all 2-step rows share. Grid page numbers below are 0-based (`softkey.page.N` takes N = page + 1) and
come from the user's EuControl layout. Labels are matched whitespace-normalised and case-insensitive.

## EuControl soft-key labels

### `captures/run/dump77.bin` (the requested source; CR/LF shown as a space)

Bank 03, top level (Pro Tools): Zoom and Navigation (03/00), Automation (03/01), Transport Extras (03/02), Modifiers
(03/03), Do To All (03/04), Do To Sel (03/05), Clip Gain (03/06), Memory Locations (03/07), User Page (03/08), OK (03/09),
Cancel (03/0a), Save (03/0b).

Grid page 69 (Pro Tools counter page): Edit Selection START, Edit Selection END, Edit Selection LENGTH, Main Counter Mode,
Sub Counter Mode, MAIN COUNTER, Bars|Beats, Minutes: Seconds, Timecode, Feet+Frames, Samples, PLAYLIST, EDITING, HOME.

Finder set (EuControl's Finder app set, bank 03 and grid page 0; not usable in Pro Tools): HIDE TOOLBAR, SHOW VIEW
OPTIONS, FINDER PREFS, PRINT, BACK, FORWARD, VIEW AS ICONS, VIEW AS LIST, VIEW AS COLUMNS, TRASH, COPY, PASTE, GET INFO,
MAKE ALIAS, SHOW ORIGINAL, ADD TO SIDEBAR, SELECT ALL, UNDO, NEW FINDER WINDOW, NEW FOLDER, NEW SMART FOLDER, OPEN
WINDOW, CLOSE WINDOW, FIND.

Also present: `8f` field-00 records with page `0xffffffff` (keyboard shortcuts such as `⌘ Z`, `⌥ ⌘ T`, and "Page 1",
"Page 3", "Page 28"); the bridge ignores them (page ≠ shown page).

### Other dumps, Pro Tools only (needed because dump77 shows few Pro Tools pages)

- Bank 03 **Automation** sub-page (dump71): Latch, Touch, Write, Off, Read, Trim, Write to Start (03/09), Write to Sel/All
  (03/0a), Write to End (03/0b).
- Bank 03 **Zoom and Navigation** sub-page (dump71): Zoom In, Track Size Up, Audio Zoom In, MIDI Zoom In, Zoom to
  Selection, Zoom Out, Track Size Down, Audio Zoom Out, MIDI Zoom Out, Zoom to Session, Zoom Toggle.
- Bank 03 **Memory Locations** sub-page (dumps 61–66): `<Mem Loc 1>`…`<Mem Loc 9>`, Home, Memory Locations 10,
  Memory Locations 2.
- Grid page 0, home (dumps 70, 71, 75): MENU, TRANS, VIEW, ELASTIC PROPS, NEW TRACKS, CLIP GAIN, EDITING, MIDI EDIT,
  AUTO BASIC, AUTO ADV, PLAYLIST, ZOOM, MEM LOC, GRP EDIT, GRP SPILL, WINDOW, LAYOUTS, SHOW/HIDE TRACKS, FREEZE COMMIT
  COLLAB, USER PAGES, TOOLS, METERS WKFLOW, COUNTER, **Mix/Edit Window Toggle** (key 0x17). All but the last are
  category keys (their pages' labels were not captured).
- Grid page 49 (dump71): Clip Gain Line, Clip Gain Info, Bypass Clip Gain, Render Clip Gain, **Undo**, **Redo**, Move
  Selection Up/Down, Toggle Track View on Tracks with Selection, Previous Clip, Clip Gain, Next Clip, Nudge Clip Gain.
- Grid page 59 (dumps 61–66): group keys (`!: <ALL>`, `a: …`, `<Group 1>`…`<Group 11>`), SHOW TRACKS IN GROUP, HIDE
  TRACKS IN GROUP, SELECT TRACKS IN GROUP, **SUSPEND ALL GROUPS**, bank keys (All-11, 12-23, …).

Never seen in any dump: Transport Extras sub-page, User Page, Modifiers, Clip Gain (bank 03), and the grid WINDOW,
AUTO BASIC, AUTO ADV, TRANS, MEM LOC pages.

## Channel strip (same on every strip; manual p.35–41)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `12` | Encoder 1 Sel | HYPOTHESIS | BOUND | Channel mode only (main-unit strips): knob push `8d 01` (opens insert / steps into send). Outside Channel mode: nothing (per-strip Inserts/Sends need N0) | 36 |
| `18` | Encoder 1 B/M/P | HYPOTHESIS | BOUND | Channel mode only: In tap `8d 09` (bypass / mute). Outside: N0 | 36 |
| `13` | Encoder 2 Sel | HYPOTHESIS | DOABLE-LOCAL | Set To Default + Sel = pan to centre: param 89 bracketed by pan touch 46. Only the fader reset is CONFIRMED (E5); pan reset HYPOTHESIS | 36, 47 |
| `19` | Encoder 2 B/M/P | HYPOTHESIS | BLOCKED | No function in Pan mode; send mute/pre and insert bypass per strip need N0 | 36 |
| `21` | Pg Dn | CONFIRMED | BLOCKED | Pages of sends/inserts per strip: N0. (Stereo pan already shows L and R together) | 37 |
| `20` | Pg Up | HYPOTHESIS | BLOCKED | Same as Pg Dn | 37 |
| `26` | Inserts | HYPOTHESIS | BLOCKED | Per-strip insert names: N0. Nearest today: `channel.inserts` for the focused track on the main unit | 37 |
| `23` | Pan | HYPOTHESIS | DOABLE-LOCAL | Pan is the default knob set: press = leave Channel mode / sends on faders for this strip's view (`toggleChannel`, `toggleSends`) | 38 |
| `27` | Byp/Spill | HYPOTHESIS | DOABLE-LOCAL | Spill part: bind existing `track.folder_spill` (VCA and folder spill). Bypass-all / mute-all-sends part: N0 | 38 |
| `22` | Sends | HYPOTHESIS | BOUND | Double press: `track.sends_on_faders`. Single press (per-strip sends): N0 | 39 |
| `0c` | Encoder 1 touch | HYPOTHESIS | BOUND | `Encoders.touch` / Channel-mode knob touch | 36 |
| `0d` | Encoder 2 touch | HYPOTHESIS (strong) | BOUND | Pan touch (param 46 / 49) | 36 |
| `42` | Rec | CONFIRMED | BOUND | `track.rec` (param 15) | 39 |
| `4e` | Input | CONFIRMED | BOUND | `track.input` (param 19) | 39 |
| `43` | Select | CONFIRMED | BOUND | `track.select`; double `track.folder_spill` | 40 |
| `44` | Solo | CONFIRMED | BOUND | `track.solo` | 40 |
| `45` | Mute | CONFIRMED | BOUND | `track.mute` | 40 |
| `46` | Auto | CONFIRMED | BOUND | `track.automation` (param 20 cycle) | 40–41 |
| `4c` | Trim | CONFIRMED | BOUND | `track.trim` | 41 |

Fader touch (`b=00`) is BOUND too (touch param 12, Option + touch reset).

## Global controls, upper panel (`a=10`; p.42–45)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `10/04` | Flip (row 1) | HYPOTHESIS | BLOCKED | Per-strip knob sets (N0) | 43 |
| `10/05` | Flip (row 2) | HYPOTHESIS | BLOCKED | N0 | 43 |
| `10/1a` | Write To: Start | HYPOTHESIS | DOABLE-SOFTKEY | "Write to  Start", 2 steps: bank 03 "Automation" (03/01, in dump77) then 03/09 (dump71) | 43–44 |
| `10/1b` | Write To: All | HYPOTHESIS | DOABLE-SOFTKEY | "Write to  Sel/All", 2 steps as above (03/0a) | 43 |
| `10/1c` | Write To: Current | HYPOTHESIS | BLOCKED | No EuControl label or command seen for Write to Current | 43 |
| `10/1e` | Write To: End **or** AllEnab | HYPOTHESIS | BLOCKED | Label unresolved (switch map Doubt 1, N2.1). If End: "Write to  End" (03/0b, 2 steps) | 44 |
| (`10/1d`?) | Write To: unswept 5th switch | unswept | BLOCKED | Address and label unknown (N2.1); Punch/Next have no label seen | 44 |
| `10/13` | Auto Enable: Inserts | HYPOTHESIS | BLOCKED | No EUCON command or label; candidates on grid AUTO BASIC / AUTO ADV pages, not captured | 45 |
| `10/14` | Auto Enable: Vol | CONFIRMED | BLOCKED | Same | 45 |
| `10/16` | Auto Enable: Pan | HYPOTHESIS (strong) | BLOCKED | Same | 45 |
| `10/18` | Auto Enable: Mute | HYPOTHESIS (strong) | BLOCKED | Same | 45 |
| `10/15` | Auto Enable: Snd Vol | CONFIRMED | BLOCKED | Same | 45 |
| `10/17` | Auto Enable: Snd Pan | HYPOTHESIS | BLOCKED | Same | 45 |
| `10/19` | Auto Enable: Snd Mute | HYPOTHESIS | BLOCKED | Same | 45 |
| `10/10` | SW Mode (Mute/Pre) | HYPOTHESIS | BLOCKED | Only meaningful with sends on strip encoders: N0; send pre/post command unknown | 45 |
| `10/11` | Sw Info | HYPOTHESIS | BLOCKED | Shows B/M/P function per encoder: needs per-strip sends/inserts (N0) | 45 |
| `10/12` | Show Val | HYPOTHESIS | DOABLE-LOCAL | Encoder displays show values instead of names: pan text (`86` params 45/48), Channel-mode values (`8e 66`), all already held | 45 |

## Global controls, lower panel (`a=10`; p.42, 46–50)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `10/2c` | Esc | HYPOTHESIS (strong) | DOABLE-SOFTKEY | "Cancel" (03/0a, dump77), 1 step; LED follows Cancel's light (lit while a save awaits confirmation, S1) | 46 |
| `10/2d` | Mode (Sel/Focus) | HYPOTHESIS | BLOCKED | No surface command to focus without selecting (param 17 is state only); Select already focuses through selection | 46 |
| `10/2e` | Solo Clear | CONFIRMED | BOUND | `solo_clear` | 48 |
| `10/1f` | Do To Sel | CONFIRMED | BOUND | `do_to_selected` (held / latched in `Bridge+DoTo`) | 46 |
| `10/20` | Do To All | CONFIRMED | BOUND | `do_to_all` | 46 |
| `10/30` | Display Mode | HYPOTHESIS | DOABLE-LOCAL | Cycle strip display: name (param 8), track # (param 30), level/headroom (meter data); Group/Name partial (param 29 is a colour, group names only from the Group page) | 40, 47 |
| `10/21` | Set To Default | HYPOTHESIS | DOABLE-LOCAL | Held/latched modifier: + Select = fader to 0 dB (param 89, as Option + touch); + EQ/DYN knob = knob push `8d 01` (E9: reset where the page supports it) | 47 |
| `10/22` | Susp Grps | HYPOTHESIS | DOABLE-SOFTKEY | "SUSPEND ALL GROUPS", 2 steps: grid page 59 (dumps 61–66; not in dump77) | 48 |
| `10/31` | Auto Susp | HYPOTHESIS | BLOCKED | No EUCON command or label seen | 48 |
| `10/34` | CF Groups | HYPOTHESIS | DOABLE-LOCAL | Bind existing `layout.menu` (layouts on the Func keys) or `track.group_spill` | 48 |
| `10/35` | CF Map / Tracks | HYPOTHESIS | DOABLE-LOCAL | Either label is doable: Tracks = a `type:` layout (param 50); Map = Channel page on faders via the sends-on-faders path. N2.6 decides which | 48–49 |
| `10/36` | CF Tracks / Plug-In | HYPOTHESIS | DOABLE-LOCAL | Tracks as above; Plug-In = `channel.inserts`. (example profile binds `layout.1` here) | 48–49 |
| `10/37` | CF Lock / Map | HYPOTHESIS | BLOCKED | Address ambiguous (N2.6); if Lock: EuControl's knob page always follows focus, no lock command | 49 |
| `10/38` | CF Plug-In / Lock | HYPOTHESIS | BLOCKED | Address ambiguous (N2.6); Plug-In doable, Lock blocked as above | 49 |
| `10/39` | CF Win | HYPOTHESIS (strong) | DOABLE-LOCAL | No window command exists; EuControl opens the plug-in window with the EQ/DYN page and closes it on Inserts (Batch C observation): toggle by `sections.show` | 49 |
| `10/3a` | CF Bank/Cycle | HYPOTHESIS | DOABLE-LOCAL | In a layout: next layout page; otherwise cycle the focused plug-in (`Sections.cycle`) | 49 |
| `10/3b` | Auto Write | CONFIRMED | BOUND | `automation.write` | 49 |
| `10/3c` | Auto Trim | CONFIRMED | BOUND | `automation.trim` | 50 |
| `10/3d` | Auto Touch | CONFIRMED | BOUND | `automation.touch` | 49 |
| `10/3e` | Auto Read | CONFIRMED | BOUND | `automation.read` | 50 |
| `10/3f` | Auto Latch | CONFIRMED | BOUND | `automation.latch` | 49 |
| `10/40` | Auto Off | CONFIRMED | BOUND | `automation.off` | 50 |
| (none) | Talkback | unswept | BLOCKED | Address unknown; talkback is XMON hardware, not host-driven | 50 |

## Dynamics section (`a=1b`; p.64–66)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `1b/04` | Lock | HYPOTHESIS (strong) | BLOCKED | EuControl's Dynamics page follows focus; no lock command | 64 |
| `1b/08` | Save | HYPOTHESIS (strong) | BLOCKED | Plug-in preset save: no EUCON command known | 64 |
| `1b/03` | Save As | HYPOTHESIS (strong) | BLOCKED | Same | 64 |
| `1b/07` | Ch Select L | HYPOTHESIS (strong) | BLOCKED | Multichannel plug-in channel select: not decoded (no capture) | 65 |
| `1b/09` | Ch Select C | HYPOTHESIS (strong) | BLOCKED | Same | 65 |
| `1b/0b` | Ch Select R | HYPOTHESIS (strong) | BLOCKED | Same | 65 |
| `1b/0c` | Ch Select Ls | HYPOTHESIS (strong) | BLOCKED | Same | 65 |
| `1b/0d` | Ch Select LFE | HYPOTHESIS | BLOCKED | Same | 65 |
| `1b/0e` | Ch Select Rs | HYPOTHESIS | BLOCKED | Same | 65 |
| `1b/06` | Master Link | HYPOTHESIS (strong) | BLOCKED | Multi-mono link: not decoded | 65 |
| `1b/14` | Sel/Link/Bypass mode | HYPOTHESIS (strong) | BLOCKED | Same | 65 |
| `1b/39` | External Key | HYPOTHESIS (strong) | BLOCKED | Side-chain on/off not on EuControl's Dynamics page (E9) | 66 |
| `1b/3a` | Key Listen | HYPOTHESIS (strong) | BLOCKED | Same | 66 |
| `1b/12` | Auto | HYPOTHESIS (strong) | BLOCKED | Plug-in automation enable: no command known | 66 |
| `1b/13` | Safe | HYPOTHESIS (strong) | BLOCKED | Plug-in automation safe: no command known | 66 |
| `1b/11` | Compare | HYPOTHESIS (strong) | BLOCKED | No command known | 66 |
| `1b/10` | Window | HYPOTHESIS (strong) | DOABLE-LOCAL | As CF Win: show the Dynamics page (opens) / Inserts page (closes) | 66 |
| `1b/02` | Cycle | CONFIRMED | BOUND | `Sections.cycle` over mapped inserts | 66 |
| `1b/05` | Bypass | CONFIRMED | BOUND | Section In `8d 09 06` | 66 |
| `1b/1e` | Page | HYPOTHESIS (strong) | BOUND | Next parameter page `8d 06` | 66 |

Knob touches (`1f 25 27 26 22 2a`) are BOUND (`Sections.touch`).

## EQ section (`a=1a`; p.68–73)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `1a/25` | LF Shape | CONFIRMED | BOUND | In tap under the LF Freq slot | 68–69 |
| `1a/38` | HF Shape | CONFIRMED | BOUND | In tap under the HF Freq slot | 68–69 |
| `1a/04` | Lock | HYPOTHESIS (strong) | BLOCKED | As DYN Lock | 71 |
| `1a/08` | Save | HYPOTHESIS (strong) | BLOCKED | As DYN Save | 71 |
| `1a/03` | Save As | HYPOTHESIS (strong) | BLOCKED | Same | 71 |
| `1a/07` | L | HYPOTHESIS (strong) | BLOCKED | Channel select: not decoded | 72 |
| `1a/09` | C | HYPOTHESIS (strong) | BLOCKED | Same | 72 |
| `1a/0b` | R | HYPOTHESIS (strong) | BLOCKED | Same | 72 |
| `1a/0c` | Ls | HYPOTHESIS (strong) | BLOCKED | Same | 72 |
| `1a/0d` | LFE | CONFIRMED | BLOCKED | Same | 72 |
| `1a/0e` | Rs | HYPOTHESIS | BLOCKED | Same | 72 |
| `1a/06` | Master Link | HYPOTHESIS (strong) | BLOCKED | Same | 72 |
| `1a/14` | Sel/Link/Bypass mode | CONFIRMED | BLOCKED | Same | 72 |
| `1a/12` | Auto | HYPOTHESIS (strong) | BLOCKED | As DYN Auto | 73 |
| `1a/13` | Safe | HYPOTHESIS (strong) | BLOCKED | As DYN Safe | 73 |
| `1a/11` | Compare | HYPOTHESIS (strong) | BLOCKED | As DYN Compare | 73 |
| `1a/10` | Window | HYPOTHESIS (strong) | DOABLE-LOCAL | As CF Win, with the EQ page | 73 |
| `1a/2a` | LF In | CONFIRMED | BOUND | Band In `8d 09 00 [slot]` | 68 |
| `1a/2e` | LMF In | CONFIRMED | BOUND | Same | 68 |
| `1a/36` | HMF In | CONFIRMED | BOUND | Same | 68 |
| `1a/3d` | HF In | CONFIRMED | BOUND | Same | 68 |
| `1a/02` | Cycle | HYPOTHESIS (strong) | BOUND | `Sections.cycle` | 73 |
| `1a/05` | Bypass | CONFIRMED | BOUND | Section In `8d 09 06` | 73 |
| `1a/43` | Page | HYPOTHESIS (strong) | BOUND | Next parameter page | 68, 73 |

## Miscellaneous controls (p.50–53)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `20/04` | Timeline: Counter | HYPOTHESIS | DOABLE-SOFTKEY | "Main Counter Mode", 2 steps: grid page 69 (in dump77). The bridge's counter renders Bars\|Beats only, so other modes need display work too | 50 |
| `20/03` | Timeline: Link | HYPOTHESIS | BLOCKED | Link Edit/Timeline: no label or command seen | 50 |
| `20/02` | Timeline: Edit/T-Line | HYPOTHESIS | BLOCKED | No label or command seen | 50 |
| `10/0c` | Assign: Inputs | HYPOTHESIS | BLOCKED | Input assign through EuControl's Input page config is not decoded | 51 |
| `10/0d` | Assign: Outputs **or** Sends | HYPOTHESIS | BLOCKED | Grid orientation unresolved (N2.6). Sends would be doable (as Inserts below); Outputs not decoded | 51 |
| `10/0e` | Assign: Sends **or** Outputs | HYPOTHESIS | BLOCKED | Same | 51 |
| `10/0f` | Assign: Inserts | HYPOTHESIS | DOABLE-LOCAL | `channel.inserts` then `channel.config` (I1 config browser: Sel steps in, B/M/P commits); not run live | 51–52 |
| `10/06` | Make Inactive: Inputs | HYPOTHESIS | BLOCKED | No surface command for make inactive (only the result is decoded, P1/P2) | 52–53 |
| `10/07` | Make Inactive: Output | HYPOTHESIS | BLOCKED | Same | 52–53 |
| `10/08` | Make Inactive: Sends | HYPOTHESIS | BLOCKED | Same | 52–53 |
| `10/09` | Make Inactive: Inserts | HYPOTHESIS | BLOCKED | Same | 52–53 |
| `10/0a` | Plug-in Auto Enable: Enab Para | HYPOTHESIS | BLOCKED | No command or label seen | 53 |
| `10/0b` | Plug-in Auto Enable: Safe | HYPOTHESIS | BLOCKED | Same | 53 |

## Transport (`a=18`; p.75–79)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `18/13` | Master Record | HYPOTHESIS | DOABLE-LOCAL | Manual: if any track is armed, disarm all; else arm all audio tracks. Taps of param 15 over tracks of type audio (param 50) | 77 |
| `18/15` | Audition | CONFIRMED | BLOCKED | Only transport commands 00–06 are decoded; candidate page bank 03 "Transport Extras" (03/02) never dumped | 78 |
| `18/16` | Pre-Roll | HYPOTHESIS | BLOCKED | Same | 78 |
| `18/17` | Mark In | HYPOTHESIS | BLOCKED | Same | 78 |
| `18/18` | Mark Out | HYPOTHESIS | BLOCKED | Same | 78 |
| `18/19` | Post-Roll | HYPOTHESIS | BLOCKED | Same | 78 |
| `18/1a` | Pro Tools Online | CONFIRMED | BLOCKED | No command or label seen | 78 |
| `18/1b` | Machine or Transport = | HYPOTHESIS (strong) | BLOCKED | Unswept, order unknown (N2.3); multi-workstation is EuControl-side | 78, 81 |
| `18/1c` | Transport = or Machine | HYPOTHESIS (strong) | BLOCKED | Same | 78, 81 |
| `18/1d` | Loop Playback | CONFIRMED | BOUND | `transport.loop` (00 06 06) | 78 |
| `18/1e` | Track Punch | HYPOTHESIS (strong) | BLOCKED | No command or label seen | 78 |
| `18/1f` | Quick Punch | CONFIRMED | BLOCKED | No command or label seen | 78 |
| `18/0e` | RTZ | CONFIRMED | BOUND | transport 05 (Go to Start) | 79 |
| `18/0f` | End | CONFIRMED | BLOCKED | Go to End EUCON command not captured (N1.7); do not guess a code | 79 |
| `18/10` | Back | HYPOTHESIS (strong) | BLOCKED | Undecoded transport command | 79 |
| `18/11` | Back & Play | CONFIRMED | BLOCKED | Same | 79 |
| `18/12` | Instant Playback | HYPOTHESIS | BLOCKED | Same | 79 |
| `18/08` | Trim | HYPOTHESIS | BLOCKED | Scrub/shuttle wheel messages not decoded | 77 |
| `18/01` | Scrub | HYPOTHESIS | BLOCKED | Same | 77 |
| `18/02` | Shuttle | HYPOTHESIS | BLOCKED | Same | 77 |
| `18/03` | Rewind | CONFIRMED | BOUND | `transport.rewind` (hold, 04) | 75 |
| `18/04` | Fast Forward | CONFIRMED | BOUND | `transport.ff` (hold, 03) | 75 |
| `18/05` | Stop | CONFIRMED | BOUND | transport 02 | 75 |
| `18/06` | Play | CONFIRMED | BOUND | transport 01 | 75 |
| `18/07` | Record | CONFIRMED | BOUND | transport 00 | 75 |

The wheel `18/00` (encoder, not a switch) is BLOCKED on the same wheel decode.

## Session management (`a=1e`; p.84)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `1e/02` | Go To | HYPOTHESIS | BLOCKED | Needs numeric track entry (no keypad decoded) and a focus command | 84 |
| `1e/01` | Clear Clip | HYPOTHESIS (strong) | BLOCKED | No clear-clip command; the Clip bit comes from EuControl's level stream, so a local clear would be overwritten. The LED (lit on any clip) is doable locally | 84 |
| `1e/03` | All Notes Off | HYPOTHESIS | BLOCKED | No command or label seen | 84 |
| `1e/04` | Publish | HYPOTHESIS | BLOCKED | DigiDelivery command; no label or modern equivalent seen | 84 |
| `1e/05` | Save | HYPOTHESIS | DOABLE-SOFTKEY | "Save" (03/0b, dump77), 1 step; LED = unsaved light. Already in `docs/examples/test-profile.json`, not a default | 84 |
| `1e/06` | Redo | HYPOTHESIS | DOABLE-SOFTKEY | "Redo", 2 steps: grid page 49 (dump71) | 84 |
| `1e/07` | Undo | HYPOTHESIS | DOABLE-SOFTKEY | "Undo", 2 steps: grid page 49 (dump71) | 84 |

## Window management (`a=1d`; p.83)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `1d/03` | Workspace | HYPOTHESIS | BLOCKED | Grid WINDOW page labels never dumped | 83 |
| `1d/04` | MIDI Event List | HYPOTHESIS | BLOCKED | Same | 83 |
| `1d/05` | Mic Pre | HYPOTHESIS | BLOCKED | Same | 83 |
| `1d/06` | Mem Loc | HYPOTHESIS | BLOCKED | Same | 83 |
| `1d/07` | Transport | HYPOTHESIS | BLOCKED | Same | 83 |
| `1d/08` | Pan | HYPOTHESIS | BLOCKED | Same | 83 |
| `1d/09` | Mix | CONFIRMED | DOABLE-SOFTKEY | "Mix/Edit Window Toggle", 2 steps: grid page 0 key 0x17 (dumps 70, 71, 75). A toggle, not "Mix"; its LEDs cannot tell which window is in front | 83 |
| `1d/0a` | Edit | HYPOTHESIS (strong) | DOABLE-SOFTKEY | Same toggle | 83 |
| `1d/0b` | Plug-In | HYPOTHESIS (strong) | DOABLE-LOCAL | As CF Win (EQ/DYN page opens the window, Inserts closes it) | 83 |

## Nudge / Bank (`a=13`; p.80)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `13/00` | Nudge ◀ | CONFIRMED | BOUND | `nudge.left` | 80 |
| `13/01` | Nudge ▶ | CONFIRMED | BOUND | `nudge.right` | 80 |
| `13/04` | Bank ◀ | CONFIRMED | BOUND | `bank.left` | 80 |
| `13/05` | Bank ▶ | CONFIRMED | BOUND | `bank.right` | 80 |

## Zoom / Navigate (`a=19`; p.80)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `19/00` | Zoom | HYPOTHESIS | DOABLE-LOCAL | Arrow mode state in the bridge; Option + Zoom = "Zoom to  Selection", double = "Zoom to  Session" (bank 03 Zoom and Navigation page, 2 steps) | 80 |
| `19/01` | Navigate | HYPOTHESIS | BLOCKED | Navigate-mode arrows (edit cursor between tracks/clips) have no label or command seen | 80 |
| `19/02` | ▲ Up | HYPOTHESIS | DOABLE-SOFTKEY | Zoom mode, vertical zoom: "Audio Zoom In" (or "Track Size Up"), 2 steps: bank 03 "Zoom and Navigation" (03/00, dump77) then the key (dump71) | 80 |
| `19/03` | ◀ Prev | HYPOTHESIS | DOABLE-SOFTKEY | Zoom mode, horizontal: "Zoom Out", 2 steps as above | 80 |
| `19/04` | Next ▶ | HYPOTHESIS | DOABLE-SOFTKEY | "Zoom In", 2 steps | 80 |
| `19/05` | ▼ Down | HYPOTHESIS | DOABLE-SOFTKEY | "Audio Zoom Out" (or "Track Size Down"), 2 steps | 80 |
| `19/06`–`19/0a` | Zoom Presets 1–5 (5 switches) | HYPOTHESIS | BLOCKED | No preset label or command seen | 80 |

## Soft keys (`a=1f`; p.85–93)

All 30 are BOUND **by position**, not by printed label: `1f/00`–`1f/17` send grid key `02/00`–`02/17` of the grid page
EuControl is showing, and the Func keys `1f/18`–`1f/1d` send bank 03 keys `03/00`–`03/05` (`Profile.defaultMain`).

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `1f/18 1a 1c 19 1b 1d` | Func soft keys 1–6 (6 switches) | HYPOTHESIS | BOUND | `softkey.03.00`–`03.05` in key order `18`–`1d`; bottom display row shows their labels. Example profile puts `softkey.page.1` on `1f/1d` | 85 |
| `1f/00`–`1f/04` | Snapshot, Group, Track, Playlist, Window | HYPOTHESIS | BOUND | `softkey.02.00`–`02.04` | 86 |
| `1f/14` | Audio Files | HYPOTHESIS | BOUND | `softkey.02.14` | 88 |
| `1f/05`–`1f/09` | Func 1, Func 2, Func 3, Modes, Tools | HYPOTHESIS | BOUND | `softkey.02.05`–`02.09` | 87 |
| `1f/15` | Show/Hide | HYPOTHESIS | BOUND | `softkey.02.15` | 89 |
| `1f/0a 0c 0e 10 12` | Mem Loc, MIDI, User, Operation, Meter | HYPOTHESIS | BOUND | `softkey.02.0a`… positional | 88–91 |
| `1f/16` | Trk Size Up | HYPOTHESIS | BOUND | `softkey.02.16`; the labelled alternative is "Track Size Up" (Zoom and Navigation page, 2 steps) | 93 |
| `1f/0b 0d 0f 11` | Auto Match, Join, Actions, Automation Modes | HYPOTHESIS | BOUND | Positional | 91–92 |
| (`1f/13`?) | Utility | HYPOTHESIS | BOUND | `softkey.02.13`; address unverified (N2.5) | 93 |
| `1f/17` | Trk Size Down | HYPOTHESIS | BOUND | `softkey.02.17`; alternative "Track Size Down" | 93 |

## Modifiers (`a=21`; p.42)

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| `21/00` | Shift | HYPOTHESIS | BOUND | `modifier.shift` | 42 |
| `21/01` | Ctrl | HYPOTHESIS | BOUND | `modifier.ctrl` | 42 |
| `21/02` | Option | HYPOTHESIS | BOUND | `modifier.option` | 42 |
| `21/03` | Command | HYPOTHESIS | BOUND | `modifier.cmd` | 42 |

## Not swept

| Address | Label | Status | Class | Action or what's missing | Manual page |
|---|---|---|---|---|---|
| unknown | Monitor section (Inputs, Cues, speaker select, Dim, Mute, Mono, …) | unswept | BLOCKED | No address; XMON-driven, not host | 96–102 |

## Counts

207 rows (strip switches once, each soft key and zoom preset counted): **BOUND 78**, **DOABLE-SOFTKEY 14**,
**DOABLE-LOCAL 17**, **BLOCKED 98**.

## Build next (most useful first)

1. **Esc `10/2c` → `softkey:Cancel`** (1 step, dump77): cancels PT dialogs, and the LED follows Cancel's light. One default line.
2. **Session Save `1e/05` → `softkey:Save`** (1 step): move it from the example profile into `defaultMain`; LED shows unsaved.
3. **Composite soft-key action** (show grid page N or bank-03 category, then press label): one bridge feature that
   unlocks every "2 steps" row: Mix/Edit, Undo/Redo, Suspend Groups, Write To Start/All, Main Counter Mode, zoom arrows.
4. **Set To Default `10/21`**: held/latched; + Select = param 89 fader reset (same path as Option + touch, CONFIRMED);
   + EQ/DYN knob = knob push.
5. **Window switches `10/39`, `1b/10`, `1a/10`, `1d/0b`**: open/close the plug-in window by showing EuControl's EQ/DYN
   page vs Inserts (observed behaviour; no command exists).
6. **Mix `1d/09` / Edit `1d/0a` → "Mix/Edit Window Toggle"** (grid page 0): daily-use window switching (needs item 3).
7. **Master Record `18/13`**: arm/disarm all audio tracks with param 15 taps, filtered by param 50.
8. **Undo `1e/07` / Redo `1e/06`** (grid page 49) and **Write To Start/All `10/1a`, `10/1b`** (bank 03 Automation page),
   after item 3.
9. **Display Mode `10/30`**: cycle Name / Track # / Level on the strip displays from params 8, 30 and the meters.
10. **CF Groups `10/34` → `layout.menu`** and **CF Bank/Cycle `10/3a`** (next layout page, or plug-in cycle): existing
    actions, default bindings only.
11. **Zoom section**: Zoom mode state plus arrows → Zoom In/Out, Audio Zoom In/Out (after item 3).
12. **Show Val `10/12`**: all encoder displays show values (pan text, Channel-mode values).
13. **Strip Byp/Spill `27` → `track.folder_spill`** and **Pan `23`** → leave Channel mode / sends on faders.
14. **Assign Inserts `10/0f`** → `channel.inserts` + `channel.config` (config browser decoded, not yet run live).
15. **Main Counter `20/04`** → "Main Counter Mode" (grid page 69), plus non-bars counter rendering.
16. **Susp Grps `10/22`** → "SUSPEND ALL GROUPS" (grid page 59).
17. **Lower encoder Sel `13` + Set To Default** → pan centre (param 89 on pan: HYPOTHESIS, test first).

Cheapest unblockers (not builds): one `--dump` session that presses bank 03 "Transport Extras" and the grid WINDOW, AUTO
BASIC and AUTO ADV pages may name commands for the BLOCKED Audition/roll/Mark, Window and Auto Enable rows; N2.1 and N2.6
test-mode presses settle `10/1e`, `10/1d`, `10/35`–`38` and `10/0d`/`0e`; N1.7 gives Go to End.
