# Feature matrix: D-Command (ICON) vs EUCON surfaces vs dcommand-bridge

Compiled 2026-11-18 from public Avid documentation and this repo's docs and code; bridge status current to 2026-12-15. Source keys like [DC 41] = document +
printed page (list at the end). "n/f" = not found in the sources read (not proof of absence).

**Legend**

| Column | ✅ | 🔶 | ⬜ | ⛔ | — |
|---|---|---|---|---|---|
| D-Command / EUCON | has it | partial | | | does not have it / n/f |
| Bridge | **Done**: verified on the console or live against EuControl + Pro Tools | **Built**: offline-tested, not yet verified | **Planned** (roadmap or parity checklist) | **Blocked** (on what is noted) | **Not planned** |

EUCON surface abbreviations: **S6** (S4/S6 with Master Module touchscreen), **S1** (8-strip fader unit), **Dock** (with
the Avid Control tablet app), **App** (Avid Control app features), **EC** (EuControl, any EUCON surface).

**Why the bridge column looks the way it does.** The bridge presents itself to EuControl as an **Avid Control app**
(iPad) surface (`docs/protocol-eucon.md`), so it gets what EuControl gives a tablet: 24 mixer strips, **one** 8-knob
Channel-view page (Inserts / Input / Dyn / EQ / Sends / Pan / Group / Mix / HEAT), the soft-key grid, transport and counter.
It does **not** get an S1's per-strip knob sets, and EuControl's Layouts and VCA/Folder Spill are S1/S3/Artist features
[UES 48, 83, 117], so the bridge rebuilds layouts and folder spill itself.

## 1. Faders, strips and banking

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Motorized touch fader ↔ track volume | ✅ [DC 41] | ✅ all [S1 37] | ✅ | dB-matched taper |
| Fader value on display while touched | ✅ [DC 40, 47] | ✅ S1 0.1 dB [S1 38]; timed modes [UES 160] | ✅ | timed modes — |
| Reset to 0 dB (Option + touch) | ✅ [DC 47] | ✅ Option / SHIFT + touch [UES 63][DK 23] | ✅ | verified on the console 2026-12-01 |
| Set to Default + Select (volume to 0 dB) | ✅ tap / hold / latch [DC 47] | n/f | 🔶 | honours Do To All / Selected; switch address `10/21` HYPOTHESIS |
| Mute / Solo / Select + LEDs, implied-mute blink | ✅ [DC 40] | ✅ [S1 36–37] | ✅ | blink in software |
| Solo Clear (lit while any solo) | ✅ [DC 48] | ✅ S6 Clear Solo [S6 97] | ✅ | |
| Rec enable, Input monitor | ✅ [DC 39] | ✅ Rec/A configurable pairs [S1 37][UES 70–71] | ✅ | |
| Range select (Shift + Select), add (Cmd) | ✅ [DC 109] | ✅ [UES 42] | 🔶 | select values 2 / 1, live-confirmed |
| Solo safe / Rec safe (Cmd + Solo / Rec) | ✅ [DC 39–40] | n/f | ⛔ | EUCON command unknown: needs a capture from a surface with Cmd |
| Select by touching a fader | — | ✅ EC pref [UES 151] | — | |
| Bank / Nudge | ✅ [DC 80] | ✅ + bank stop [S1 44–45] | ✅ | bridge-side offset |
| Home / End bank | — | ✅ S1 [S1 45] | — | |
| Any mix of units; bank by whole surface | ✅ 8/24/40 strips [DC 3] | ✅ [UES 47] | ✅ | `units` pref |
| Bank justification (small session at main unit) | ✅ BnkJus [DC 26, 91] | ✅ S6 [S6 199] | 🔶 | `bank_align` |
| Strips follow track insert / move / delete / inactive | ✅ | ✅ | 🔶 | fixed offline, console check pending |
| Hide closed-folder members / hidden tracks | ✅ CF pref [DC 28] | ✅ per banking / layout / spill [UES 54–55] | 🔶 | closed-folder members only |
| Scroll to Track / Scroll into View banks surface | n/f | ✅ [UES 47–48] | 🔶 | bridge banks to the focused track (pref `follow_focus`) |

## 2. Layouts and spill

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Custom fader layouts (any track on any strip) | ✅ Custom Groups, 8 per session [DC 126–127] | ✅ S1/S3 [UES 83–92]; S6 [S6 184–197] | 🔶 | tracks by name, blanks, pages |
| Blank strips in a layout | — | ✅ [UES 86][S6 188] | 🔶 | |
| Store / recall from the surface | ✅ [DC 127] | ✅ S1 SHIFT + Track Color 1–8 [S1 45] | 🔶 | `layout.N`, `layout.store.N` |
| "Attention track" strip inside a layout | — | ✅ ATT. TRACK [UES 86] | — | |
| Auto-assign strips (bank around locked strips) | — | ✅ [UES 86, 88] | — | |
| Recall banked position with layout | — | ✅ [UES 163] | — | |
| Layouts saved with the session; import/export | ✅ in session [DC 126] | ✅ session + Titles [UES 91, 163] | 🔶 | in the bridge profile, not the session |
| Folder open/close from the surface | — | ✅ soft keys, nested [UES 49–57] | 🔶 | `track.folder_open` |
| Folder spill (double-press Sel) | — | ✅ [UES 51–54] | 🔶 | at one edge; members by param 81 (fixed after the 2026-12-01 console session) |
| Recall last spilled (Nudge + Nudge) | — | ✅ [UES 52] | — | |
| Sync PT folder state with spill | — | ✅ [UES 54] | — | |
| VCA spill | ✅ Bypass/Spill → Custom Faders [DC 129] | ✅ S1/S3 [UES 117–121]; S6 [S6 156] | ✅ | double-press Select on a VCA: members from the Mix page (live: VCA 1 → Audio 17–20) |
| Spill zones / multi-master | — | ✅ S6 two zones [S6 198–200]; 2+ S1 [UES 53] | 🔶 | fixed edge only (`sends_align`) |
| Spill / show tracks by type | ✅ CF Tracks mode [DC 129] | ✅ S6 Type [S6 90]; App filters [AC 40] | 🔶 | layouts by type (VCA, Aux, …; param 50) |
| Strip lock (pin a track) | — | ✅ S6 [S6 93] | — | |

## 3. Track selection and attention

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| EQ/DYN sections follow the attentioned track | ✅ Focus [DC 40, 56] | ✅ attention [UES 40][S6 100] | ✅ | follows EuControl focus (param 17) |
| Focus a track from the console (Select/Focus mode) | ✅ [DC 46, 109] | ✅ Sel attentions [UES 41–42] | ⬜ | |
| Attention follows DAW clicks | n/f | ✅ EC settings per area [UES 42–43] | 🔶 | inherited from EuControl, not tested per trigger |
| Auto-bank to selected / attentioned track | — | ✅ [UES 44, 149][S6 47] | 🔶 | `follow_focus` pref, off by default |
| Dedicated attention fader | ✅ FCStrp duplicate [DC 90, 110] | ✅ Dock fader [DK 23]; S6 Automation Module [S6 2] | 🔶 | pref `focus_strip`: last strip, kept out of banking |
| Do to All / Do to Selected | ✅ tap / hold / latch [DC 46] | ✅ Option / Option+Shift [S6 111][UES 109] | 🔶 | tap / hold / latch (fixed after the 2026-12-01 console session) |
| Modifier keys on the surface | ✅ [DC 42] | ✅ S1 Track Color modifiers [S1 46] | 🔶 | |

## 4. Knob sets and encoder modes

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Pan on strip encoders (stereo L/R) | ✅ [DC 38] | ✅ S1, right pan via Page [UES 62–63] | 🔶 | mono + stereo L verified PT→console; right pan built |
| Sends on strip encoders, page A→J | ✅ [DC 37, 39] | ✅ S1 Aux, Normal mode [S1 42] | ⛔ | needs S1-style per-strip knob sets (capture N0) |
| Inserts on strip encoders (names, push to open) | ✅ [DC 37] | ✅ S1 Inserts [S1 41] | ⛔ | same |
| B/M/P: send mute / pre, plug-in bypass | ✅ [DC 36, 111] | ✅ encoder In / Sel [UES 110][S1 39] | ⛔ | same (focused track via Sends page is possible) |
| Channel mode: 8 params of one track across strips | 🔶 CF Plug-In mode [DC 48, 129] | ✅ S1 [S1 40] | ✅ | `channel.<page>` on the main unit's upper encoders; live: Audio 16 inserts |
| Flip knobs ↔ faders | ✅ 2 Flip switches [DC 43, 112] | ✅ S1 [S1 43]; S6 per row [S6 106] | ⛔ | per-strip: N0 |
| Sends of one track on the faders | — | ✅ macro Sends + Channel + Flip [UES 192] | 🔶 | double-press Sends; live-tested |
| Encoder Sel = secondary param (Freq ↔ Q) | ✅ | ✅ [S1 39] | ✅ | all four EQ bands (live, EQuilibrium) |
| EQ / Dyn plug-in cycling | ✅ Cycle [DC 66, 73] | ✅ press EQ/Dyn again [UES 105] | ✅ | bridge-side over mapped inserts (live: EQuilibrium → AIR Enhancer → IVORY5); re-pressing the page does not cycle (L1) |
| Plug-in bypass | ✅ [DC 66, 73] | ✅ S1 X switch [S1 44]; App In [UES 96] | ✅ | bypasses the EQ/DYN section |
| Multi-page plug-ins (Page) | ✅ [DC 66, 68] | ✅ Page > [S1 44] | ✅ | live: "Pg n/m", EQ 3 pages, DYN 4; knobs jump to their page; console addresses unverified |
| Plug-in window open/close | ✅ Window [DC 66, 73] | ✅ [UES 96, 149] | 🔶 | EuControl opens it with the EQ/DYN page (observed) |
| Insert a plug-in / assign a send (Config) | ✅ Assign [DC 51–52] | ✅ [UES 99–102, 107–109] | 🔶 | `channel.config` in Channel mode: Sel steps in, B/M/P commits (not run live: changes plug-ins) |
| Plug-in presets | ✅ Cmd + Page [DC 57] | ✅ Config [UES 96–97] | — | |
| Plug-in settings copy / paste | ✅ [DC 58] | ✅ App [UES 103] | — | |
| Group membership / suspend | ✅ CF Groups, Suspend [DC 48, 127] | ✅ S1 Group knob set [UES 76–77] | 🔶 | `channel.group` puts EuControl's Group page on the encoders (contents not yet seen) |
| Track I/O assign | ✅ [DC 51–52, 105] | ✅ Input / Mix knob sets [UES 71–74] | — | |
| Send pan | ✅ [DC 36, 39] | ✅ [UES 111] | — | |
| Mic pre / Instrument / HEAT | ✅ [DC 36–38, 110] | ✅ [UES 75][S1 42] | — | |

## 5. Plug-in mapping

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Standardized EQ / Dyn maps | ✅ fixed section roles [DC 62–70] | ✅ [UES 95, 115] | ✅ | EuControl's EQ/DYN pages |
| Manufacturer Inserts map | ✅ CF Plug-In [DC 129] | ✅ [UES 95] | ✅ | live: unmapped knob reaches an insert's parameter (LF Q -> IVORY5 Lo_Q) |
| User custom knob maps (pages, peer knobs) | ✅ Learn / .pim [DC 59–60, 132] | ✅ [UES 112–116][S6 147] | 🔶 | engine, profile `plugin_maps` and the app's Plug-in maps editor |
| Auto-map parameter names to EQ/DYN roles | — | — | 🔶 | bridge-only (`PluginMaps.swift`) |
| Plug-in params on faders (custom fader maps) | ✅ Map modes [DC 131–132] | ✅ S6 only [S6 147, 201–207] | — | |

## 6. Soft keys, user keys, macros

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Soft key bank with displays, paged | ✅ 6 keys, 6-char displays [DC 85] | ✅ Dock 16 [DK 21]; App 4×6 pages [AC 36]; S6 2×15 [S6 59] | 🔶 | EuControl keys by label; grid paging HYPOTHESIS |
| D-Command soft keys show assigned labels | ✅ native | — | 🔶 | bottom row names the Func keys' EuControl keys |
| Any switch → soft key, LED follows key | 🔶 User page [DC 89] | ✅ [UES 174, 192][S1 46] | 🔶 | `softkey:<label>`; auto-match in app |
| Macros (multi-command, delays, keystrokes) | — | ✅ [UES 185–192] | 🔶 | built in EuControl, triggered by label |
| Single / double / hold per switch | 🔶 a few doubles [DC 50] | 🔶 hold-mode + Select, double-press Sel [S6 63][UES 51] | 🔶 | gesture engine |
| Remap strip switches | — | ✅ S6 Channel Keys [S6-22.12 7]; S1 Rec/A [UES 70] | 🔶 | strip template |
| Dialog OK / Cancel from the surface | ✅ Escape / Enter [DC 85] | ✅ S6 [S6 111]; Dock [DK 22] | 🔶 | Esc presses EuControl's "Cancel" key (Esc address HYPOTHESIS); Enter not mapped |
| Footswitch | ✅ [DC 19, 139] | ✅ [UES 70, 159] | ⬜ | |
| MIDI CC on faders | — | ✅ [UES 164] | — | |

## 7. Automation

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Per-strip mode cycle + RD/TC/LT/WR/TM LEDs | ✅ [DC 40–41, 113] | ✅ Rec/A [S1 37–38]; F key [S6 152] | ✅ | Shift-backward live-tested |
| Global mode switches, Trim | ✅ [DC 49] | ✅ Dock Left Control [DK 21] | ✅ | |
| Write To All / Start / End / Punch / Next | ✅ [DC 43–44] | ✅ Dock [DK 21]; S3 F-keys [UES 130] | ⬜ | |
| Preview / Punch / Capture / Join / AutoMatch | ✅ [DC 91–92, 113–116] | ✅ Dock [DK 21] | ⬜ | soft keys by label could cover these |
| Automation Suspend | ✅ [DC 48] | ✅ Dock Suspend [DK 21]; Suspend All Faders [UES 152] | ⬜ | |
| Automation enable per type | ✅ [DC 45] | 🔶 plug-in enable only [UES 131] | ⬜ | |
| AutoMatch indicators | ✅ arrow LEDs [DC 41] | ✅ App [UES 123] | — | EUCON data not decoded |
| Encoder auto LEDs (R/W per parameter) | ✅ [DC 36] | ✅ [S1 37–38] | ⬜ | |
| Show a control's automation lane | ✅ Cmd+Ctrl + touch [DC 113] | ✅ App [UES 130] | — | |

## 8. Transport, navigation, jog

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Play / Stop / Rew / FF | ✅ [DC 75] | ✅ [DK 23] | ✅ | |
| Loop Playback | ✅ [DC 78] | ✅ [DK 23] | ✅ | live-tested; console untested |
| Record | ✅ [DC 75] | ✅ [DK 23] | 🔶 | transport `00`; LED flashes with EuControl's armed state (iPad capture 2026-12-01) |
| RTZ | ✅ [DC 78] | ✅ Dock SHIFT layer [DK 23] | 🔶 | transport `05` (Go to Start) |
| End / Back+Play / Pre-Post roll / rec mode | ✅ [DC 78–79] | ✅ Dock SHIFT layer [DK 23] | ⬜ | |
| Jog / Shuttle / Scrub wheel | ✅ [DC 76–77] | ✅ [UES 77–78][S6 108] | ⬜ | EUCON wheel messages not decoded |
| Wheel zoom / scroll, Mark In/Out, Move Sel | ✅ [DC 76, 79] | ✅ [UES 78] | ⬜ | |
| Main counter | ✅ 7-seg, formats [DC 103] | ✅ App main/sub [AC 40] | 🔶 | bars\|beats only |
| Memory locations / markers | ✅ Mem Loc soft keys [DC 88, 94] | ✅ App marker timeline [UES 79–82] | ⬜ | EuControl sends Mem Loc labels on soft keys |
| Mix / Edit window, close window | ✅ [DC 83] | ✅ S1 Mixer / Close [S1 45] | ⬜ | |

## 9. Metering

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Strip level meters + clip | ✅ 2 × 32-seg [DC 30, 103] | ✅ S1 OLED [S1 38] | ✅ | stereo L/R, mono level, peak hold; Master from the `95` level stream 🔶 |
| Gain reduction on strip meters | ✅ GrChan [DC 89, 130] | ✅ App mixer GR [AC 26] | ✅ | mono, on the printed scale (10 dB GR reads −10); stereo L/R+GR 🔶 |
| Meter display options (compact range, overlays) | 🔶 RefLvl, pre/post [DC 89] | ✅ App Meter Strip Designer [AC 43] | 🔶 | `meter_range`, `meter_stereo` |
| EQ/DYN output + GR meters | ✅ [DC 67, 73] | — | ✅ | |
| Main-unit meter bridge (outputs / focused track) | ✅ CtrMtr [DC 89, 103] | ✅ S6 Master Meter Modules [S6 124] | ⬜ | |
| Encoder-ring meters (sends, inserts, VCA slaves) | ✅ [DC 30, 89] | n/f | ⛔ | per-strip knob sets (N0) |
| Waveforms, Universe overview | — | ✅ S6 Display Modules [S6 1, 97]; App Universe [S6 36][UES 81] | — | no such hardware |

## 10. Displays and track colours

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Track name (6 chars) | ✅ [DC 40] | ✅ S1 OLED [S1 38] | ✅ | status messages when no data |
| Display modes (track #, group, headroom) | ✅ [DC 40, 47] | ✅ track numbers [S1 38][UES 152] | ⬜ | |
| Group ID / GRP LED | ✅ [DC 41] | ✅ App Group ID [AC 27] | ⛔ | data decoded (param 29 = group colour); GRP LED address unknown: switch test mode |
| Group spill | ✅ CF Groups [DC 127] | ✅ [UES 76–77] | 🔶 | `track.group_spill`: tracks sharing the group colour |
| Track colour on surface | — | ✅ S6 strips [S6 1]; S1 Track Color keys [S1 45] | — | no colour hardware |
| Layout breaks / layouts by track colour | — | ✅ S6 Display Breaks On Track Color [S6 47] | 🔶 | layouts by colour follow recolouring; param 27 HYPOTHESIS |
| Display sleep / brightness | ✅ [DC 138–139] | ✅ [UES 157, 160] | ⬜ | maybe console firmware |

## 11. Monitoring, workstations, app, configuration

| Feature | D-Command | EUCON | Bridge | Notes |
|---|---|---|---|---|
| Control-room level, sources, speakers, talkback | ✅ XMON, standalone [DC 3, 96–102] | ✅ App Monitoring view + EUCON Monitor [UES 138–140]; Dock CR knob [DK 24] | — | XMON drives it, not the host |
| Assignable knob (hover a PT parameter) | — | ✅ Dock / S6 jog [UES 63–65] | — | |
| Control two or more workstations | ✅ Multi-mode, 2 systems, Machine switch [DC 81] | ✅ S6 up to 8 [S6 3, 56]; EC attach/detach [UES 145–146] | — | EuControl-side; untested |
| Lock transport / monitor to an application | — | ✅ [UES 147–148] | — | EuControl-side |
| Touch-screen views (Mixer, Tracks, Channel, Meters) | — | ✅ App [AC 25–36]; S6 Master Module [S6 29–49] | — | no screen; Mac app edits only |
| Surface configuration GUI | 🔶 Console Prefs / Utility soft keys [DC 89–93, 133] | ✅ EuControl Settings [UES 142–170] | 🔶 | SwiftUI console-skeleton editor |
| Save / load user config | — | ✅ appsets [UES 174]; S6 user prefs [S6 213] | 🔶 | profile JSON (changes only) |
| Surround / Atmos panning | ✅ multichannel pan [DC 38] | ✅ [UES 132–137][AC 33] | — | |
| Recovery: PT restart, reconnect, network drop | — | — | ✅ | bridge-only |

## Gaps worth building

EUCON features the bridge could give the D-Command and has not built, by value. "Data" says whether we already have
what's needed from EuControl.

| # | Gap | EUCON reference | Hardware fit | Data |
|---|---|---|---|---|
| 1 | **Channel mode on the main-unit encoders**: the attentioned track's 8-knob page (Inserts, Sends, Dyn, EQ, Pan, Group, Mix) across the 8 main-unit strips' upper encoders, names and values on their 6-char displays, B/M/P = In, encoder Select = Sel | S1 Channel mode [S1 40–43] | Good: 8 strips × encoder + display + B/M/P matches the S1's 8 knobs + In/Sel. Gives Sends and Inserts on knobs (focused track) without waiting for N0 | Have (one 8-knob page, I1/S2). Conflicts with the EQ/DYN sections sharing that page |
| 2 | **Transport and automation keys via soft keys by label**: Record, RTZ / End, Back+Play, pre/post roll, Write To *, Suspend, Preview / Punch / Capture / Join, OK / Cancel | Dock Transport and Left Control [DK 21–23] | Good: the D-Command has dedicated switches for all of these [DC 43–44, 48, 75–79, 85] | Partly: Record and RTZ built (2026-12-01), Esc / Save bound to soft keys; the rest need a reachable soft-key page |
| 3 | **EQ / Dyn Cycle switch** steps to the next EQ or Dyn plug-in | [UES 105][S1 42] | Exact: D-Command Cycle switches [DC 66, 73] | Likely have: re-pressing the EQ/Dyn page button (unverified) |
| 4 | **Auto-bank to the attentioned track** (bank only when it is off the surface) | [UES 44, 149] | Good | Have (param 17) |
| 5 | **Attention fader**: one strip (or a layout slot) always shows the attentioned track | Dock fader [DK 23]; ATT. TRACK [UES 86] | Good: matches D-Command FCStrp [DC 90, 110] | Have |
| 6 | **Layout depth**: auto-assign strips inside a layout, recall banked position, recall last spilled (Nudge + Nudge), sync PT folder state with spill | [UES 52, 54, 86, 163] | Good: Custom Faders Tracks/Groups switches and Nudge exist | Have |
| 7 | **Custom knob maps in the app** (pages, peer knobs on encoder Select), applied to the EQ/DYN sections | [UES 112–116] | Good: sections have fixed roles; Select gives the peer layer | Have (I1 names) |
| 8 | **Memory locations on the D-Command soft keys** (6 labels per page) | [UES 79–82]; D-Command Mem Loc [DC 88] | Good: 6 soft keys with 6-char displays | Have (bank 03 Mem Loc labels, dump 66) |
| 9 | **Group knob set**: group membership and suspend on the encoders; GRP LED | [UES 76–77][AC 27] | Fair: GRP LED and Suspend Groups exist [DC 41, 48] | Partly: Group page listed, not decoded |
| 10 | **Insert / send assign and plug-in presets** through Config | [UES 96–102, 107–109] | Fair: deep menus on 6-char displays, but the D-Command does the same natively [DC 51–52] | Have (I1 config browser) |
| 11 | **AutoMatch and per-parameter auto LEDs** | [UES 123][S1 37–38] | Exact: AutoMatch arrows and encoder auto LEDs [DC 36, 41] | Unknown: not decoded |
| 12 | **Per-strip Sends / Inserts / Flip** (send A on every strip, B/M/P mute/pre, ring meters) | S1 Aux / Inserts / Flip [S1 41–43] | Exact: the D-Command's core strip modes [DC 36–39, 43] | ⛔ N0: needs S1 emulation or a knob-slot experiment |
| 13 | ~~VCA spill~~ built: Mix page lists a focused VCA's tracks (L1) | [UES 117–121] | Exact | Have |
| 14 | **Workstation switching** through EuControl's external workstations | [UES 145–146] | Fair: map the Machine switch [DC 81] to a soft key | Untested |

Also planned (bridge and app, beyond the tables above):
- A default soft-key assignment set, and an importable EuControl soft-key page holding every key the defaults use
  (needs an EuControl export file to learn the format).
- Per-plug-in "main control" on the strip encoder when encoders show inserts (Threshold on a compressor, …).
- Sends I–J (EuControl's Sends page shows A–H); stereo GR per side, if EuControl ever reports it.
- App: learn mode (press a switch to select it), light commands, per-strip meter modes and hold times, the global
  sections drawn and mirrored on the on-screen console.
- Ideas from high-end consoles (S6, DiGiCo, RIVAGE, dLive): `docs/console-research.md`.
- Console checks for built features: `docs/console-test-plan.md`.

Out of reach on this hardware: track colours on the surface, waveforms and Universe views, touch-screen editing,
graphical Atmos panning.

## Sources

Avid public documentation (downloaded from resources.avid.com; printed page numbers):
- **[DC]** D-Command Guide, `docs/D-Command_Guide.pdf` (PDF page = printed + 6). Parity detail per feature:
  `docs/feature-checklist.md`.
- **[S1]** Avid S1 Guide v2025.12 — https://resources.avid.com/SupportFiles/ProMixing/Avid_S1_Guide_v2025.12.pdf
- **[UES]** Using EuControl Surfaces v2025.12 (Control app, Dock, S1, S3, Artist) —
  https://resources.avid.com/SupportFiles/ProMixing/Using_EuControl_Surfaces_v2025.12.pdf
- **[AC]** Avid Control and Avid Control Desktop Guide v2025.12 —
  https://resources.avid.com/SupportFiles/ProMixing/Avid_Control_Guide_v2025.12.pdf
- **[DK]** Avid Dock Guide v2022.12 — https://resources.avid.com/SupportFiles/ProMixing/Avid_Dock_Guide_v2022.12.pdf
- **[S6]** Avid S4/S6 Guide v2021.6 — https://resources.avid.com/SupportFiles/ProMixing/S4_S6_Guide_v2021.6.pdf
- **[S6-22.12]** What's New in Avid S4/S6 v2022.12 (Channel Keys) —
  https://resources.avid.com/SupportFiles/ProMixing/Whats_New_in_S4_S6_v2022.12.pdf

Project status: `docs/console-test-plan.md`, `docs/switch-audit.md`, `docs/feature-checklist.md`, `docs/protocol-eucon.md`,
`docs/capture-requests.md` (N0), `swift/Sources/DCommandKit/Bridge/*.swift`, `swift/Sources/DCommandApp/*.swift`.
More S6 / DiGiCo / Yamaha / A&H detail: `docs/console-research.md`.
