# Console research: control-surface flexibility on high-end desks

What the flagship surfaces let users configure, what users praise, and how much of it the D-Command bridge can do.
Researched 2026-11-18. Markers like [A1 p.188] point to the Sources list (§4). **UNVERIFIED** = not confirmed in a
primary source. "Excerpt" = a search-engine excerpt of a forum or news page whose full text blocked automated fetching
(Cloudflare or HTTP 403). Treat excerpts as paraphrase, not quotation.

Scope: Avid S6 (S4 where it behaves the same), DiGiCo SD + Quantum (one shared software, [D1]), Yamaha RIVAGE PM
(PM10/7/5/3 share firmware), Allen & Heath dLive (firmware V1.9 guide plus V2.0x release notes).

## 1. Feature matrix

### A. Fader layouts and navigation

| Feature | Avid S6 | DiGiCo SD / Quantum | Yamaha RIVAGE PM | A&H dLive |
|---|---|---|---|---|
| User-defined fader layouts | **Layouts**: pick tracks in the Tracks matrix and tap a strip to place them, in the order you selected them [A1 p.186–187]. Double-tap Assign to copy the currently banked tracks into a layout [A1 p.190] | Any channel on any fader: ASSIGN / UNASSIGN / SWAP / MOVE FADERS LCD modes; Layout > Fader Banks to move, copy, swap or lock whole banks [D1 p.56–58, 79–80] | **Custom Fader Banks** per bay (brochure: 6×2 per bay [Y5]; current specs: 6×5 per bay, excerpt [Y8]); SET BY SEL assigns a channel by pressing its [SEL] [Y1 p.18] | **Strip Assign**: drag and drop any mix of inputs, FX, mixes, DCAs and MIDI strips onto 6 layers per bank [L1 p.78] |
| Blank / spacer strips | Yes: an unassigned strip that is included in the layout recalls blank [A1 p.188] | Yes: UNASSIGN leaves the strip "blank"; MOVE>> pushes blanks around [D1 p.57–58] | Yes: CLEAR removes a fader assignment, INSERT adds 1–4 slots [Y1 p.18] | Yes: drag a channel out to unassign [L1 p.78]. Spacers in the user meter views [L1 p.32] |
| Capacity / virtual strips | 8–256 virtual strips per layout, navigated with bank/nudge [A1 p.185]. Up to 4 **Swap layers** per strip [A2 p.5]. 48 layouts per PT session [A4] | Per section: layers × banks (Q338: 3 layers of 4 banks per 12-fader section) [D2] | 6 banks per bay (×2 or ×5, see above) [Y5][Y8] | 6 layers per fader bank [L1 p.78] |
| Partial recall | Only strips "scoped" at store time change; the others keep their tracks [A1 p.187–188] | Bank lock guards against accidental clears [D1 p.80] | Bay [HOME] key: hold to store the bay's layer and screen, press to recall [Y4 p.16] | **Strip Assign Libraries**, recallable from a SoftKey (V2.00) [L2 p.4] |
| Track matching on recall | By unique track ID, then name, then track number, so layouts survive in templates [A1 p.191] | n/a (fixed channel numbers) | n/a | n/a |
| Independent zones / layer link | L/R spill zones bank independently of the rest [A1 p.199] | Left/right/master sections bank independently [D1 p.79] | Each bay selects its own layer [Y4 p.18] | **Layer Link** per bank: link or unlink layers across banks [L1 p.82] |
| Pin / freeze a strip | Strip Lock: hold Attention + Rec [A1 p.93] | UNVERIFIED | UNVERIFIED | Frozen strips stay across layers and, optionally, during spills (V1.90 "Freeze In Layers") [L3][L1 p.83]. Gesture UNVERIFIED for dLive (an Avantis review describes a Freeze key [L6]) |
| Surface follows selection | Banking can follow selection, attention or both; PT windows can follow banking [A1 p.90] | "Fader Assigns Channel" / "Solo Assigns Channel" options [D1 p.110–112] | UNVERIFIED | "Sync Selected Layer with Surface" in Strip Assign [L1 p.78] |

### B. Spill and grouping

| Feature | Avid S6 | DiGiCo SD / Quantum | Yamaha RIVAGE PM | A&H dLive |
|---|---|---|---|---|
| VCA / DCA spill | Hold Menu, then spill to adjacent strips or to zone L/R; LEDs show master/slave; auto-spill on attention [A1 p.156–157][A6] | Control Group Spill from the CG strip or by macro (V1272+) [D1 p.133] | DCA Rollout [Y5] | DCA/MCA Spill: numerical or strip order, keep the DCA master in view, auto or manual banks, right-to-left [L1 p.82–83] |
| Folder spill | Folder members spill like VCAs, to zones or auto-spill on attention; folder open/close can sync with spill [A1 p.94] | n/a | n/a | n/a |
| Set / type spill | Spill a layout, a track type or a whole workstation into a zone [A1 p.200] | **Set Spill**: named sets of any channels, spilled from the panel or a macro [D1 p.83] | UNVERIFIED | DCA spill via SoftKey, DCAs as fader-less "population groups" [L1 p.82] |
| Spill indication | Colour-coded Spill/Menu switches per spill type [A1 p.200] | Tick on the spilled set [D1 p.83] | UNVERIFIED | Mix name framed when a DCA spill is active [L1 p.6] |

### C. Sends and Flip

| Feature | Avid S6 | DiGiCo SD / Quantum | Yamaha RIVAGE PM | A&H dLive |
|---|---|---|---|---|
| Sends on faders | Through Flip (below) | **Aux to Faders**, e.g. triggered by soloing an aux; pans optional [D1 p.112] | [SENDS ON FADER] key; [ON] becomes send on/off; Shift + SoF skips the bus popup [Y4 p.16–17][Y2 p.10][Y3] | Press a Mix key; "No Sends On Faders" pref disables it [L1 p.81] |
| Flip knobs ↔ faders | Master Flip: each press flips the next knob row to the faders; volume goes to the knobs [A1 p.106] | Via Aux to Faders (UNVERIFIED for general flip) | n/a beyond SoF (UNVERIFIED) | n/a beyond sends on faders (UNVERIFIED) |

### D. Keys and macros

| Feature | Avid S6 | DiGiCo SD / Quantum | Yamaha RIVAGE PM | A&H dLive |
|---|---|---|---|---|
| Assignable keys | Soft key banks on the Master and Automation modules, paged, colour-coded; appsets import/export/factory [A1 p.60–64] | LCD "smart key" macros: 8 or 40 per console in banks (Q5: 4×10; Q338: 4×10) [D1 p.152][D2][D3] | **User Defined Keys** 12 × 4 banks, with displays [Y4 p.14][Y5] | Up to 26 SoftKeys per surface [L1 p.80] |
| Multi-command keys | One key holds several EUCON, keystroke, page and surface commands, each with an Initial Delay (ms) and a feedback choice [A1 p.66–67, 75] | Macro Editor: ordered command list, almost any console command, from/to channel ranges and values [D1 p.154–155] | One function per key (UNVERIFIED that chains exist) | **Actions** (V2.00): mutes, assignments, levels, processing in/out, ABCD, MIDI from one SoftKey [L2 p.4] |
| Learn / capture | n/a | **Capture**: perform actions on the console and they are recorded into the macro [D1 p.155] | n/a | n/a |
| Press behaviours | Modifier locks: extra layers per soft key; hold Ctrl for layer 2 [A1 p.61, 64]. Hold an auto-mode key, then press Select [A1 p.63] | Alternating On / Off actions, each with its own text and colour [D1 p.156] | Latch / unlatch per function, e.g. hold to show port names [Y1 p.5] | Momentary or latching (talkback groups); SIP needs a 1 s hold; Invert LED [L1 p.80–81] |
| Per-strip key remap | **Channel keys** (2022.12): remap strip switches, per track type, with Attention- and Menu-held layers [A3 p.7] | n/a | n/a | MIDI strips: any fader, rotary or key sends custom MIDI [L1 p.79] |
| External triggers | GPIO [A1 p.64] | GPI, MIDI PC, OSC, keyboard F1–F8, next/prev snapshot, fader start (fader up/down, mute on/off, any/all) [D1 p.155–156] | UNVERIFIED | Custom MIDI SoftKey [L1 p.80] |

### E. Encoders and the selected channel

| Feature | Avid S6 | DiGiCo SD / Quantum | Yamaha RIVAGE PM | A&H dLive |
|---|---|---|---|---|
| Selected / attention channel | Attention track: knob zones and an expand fader zone follow focus [A1 p.201, 207]; central attention fader [A4] | A hardware channel strip per screen [D2] | **Selected Channel** section, Touch Sense knobs [Y4 p.10][Y5] | Harmony UI: wrap-around rotaries around the touchscreen [L1 p.6] |
| Strip encoder modes | Function select (Ins, Sends, Pan, EQ, Dyn…) and Expand of one function across many knobs [A1 p.201–202] | 7 quick-select buttons per screen reassign the rotaries [D2] | Screen Encoder (12 on-screen params) vs Channel Encoder per bay [Y4 p.16–17] | Gain, Pan, Sends + 4 Custom rotaries; functions chosen per console [L1 p.79, 81] |
| User-defined knobs | Custom Knobs (multi-page maps) [A1 p.147] | n/a | **User Defined Knobs** 4 × 4 banks [Y5] | Custom rotary functions (HPF/LPF, thresholds, width…) [L1 p.81][L3] |
| Touchscreen + hardware | Master Module touchscreen [A1 p.29] | Touch a control, then the Touch-Turn encoder adjusts it [D1 p.155] | [TOUCH AND TURN]: touch a screen knob, then turn [Y4 p.16] | Touch a box, then the screen rotary adjusts it [L1 ch.1–3] |
| Plug-in parameter maps | Custom Knob / Custom Fader maps, unlimited pages; spill a plug-in to knobs by clicking it in PT [A1 p.147][A4] | Internal Spice Rack FX only (no user maps, UNVERIFIED) | UNVERIFIED | n/a (internal FX) |

### F. Metering and visual feedback

| Feature | Avid S6 | DiGiCo SD / Quantum | Yamaha RIVAGE PM | A&H dLive |
|---|---|---|---|---|
| Meter point | Follows the DAW [A1 p.273] | Inputs and outputs separately: pre-trim, post-trim, pre-fader, post-fader; ballistics and hold times [D1 p.114–115] | Selectable; V3 adds PRE GC and PRE D.GAIN [Y1 p.10] | Inputs and mixes separately, several taps each; also drives the surface LEDs [L1 p.32] |
| GR metering | GR on fader modules (between the level meters) and on display modules; compression / expansion / sum per PT pref [A1 p.273] | UNVERIFIED on the surface | Dynamics LEDs per strip, GR in the Selected Channel [Y4 p.10, 17] | GR + gate on the meter pages [L1 p.32] |
| Meter bridge / views | Display Modules; Master Meter Modules with 8–32 tracks, Meter Layouts linked to track layouts [A1 p.185] | SD7 master meter bridge rows locked to banks; up to 12 pinned meters [D1 p.80, 83] | Meter bridge on screen; custom meter area (V3) [Y5][Y1 p.18] | 4 configurable User meter views with spacers and rows [L1 p.32] |
| Channel colour on the surface | Strips inherit track colour from the DAW [A1 p.1] | LCD colour by channel type / function mode; bank button colours [D1 p.55, 80] | Channel colour indicator per strip [Y4 p.17] | Name and colour per channel (7 colours + off) [L1 p.6] |
| Key colour / text by state | Inactive and active states, each with its own icon, text and colour [A1 p.68] | On/Off text and colour per macro [D1 p.156] | Key displays show the assigned function [Y4 p.14] | Invert LED option [L1 p.80] |

### G. Scenes, safes and profiles

| Feature | Avid S6 | DiGiCo SD / Quantum | Yamaha RIVAGE PM | A&H dLive |
|---|---|---|---|---|
| Scenes / snapshots | DAW-side. Layouts store knob functions [A1 p.191] | Snapshots with Global and per-snapshot Recall Scope, plus channel Safes [D1 p.96–97] | Scenes with Recall Safe, Focus Recall, Overlay, Isolate [Y5] | Scenes with Recall Filters, Global Safes, scene update modes [L1 p.47–53] |
| Surface config in scenes | Layouts and user prefs saved to Titles and sessions [A1 p.213] | Session file (bank layout in snapshots UNVERIFIED) | Custom fader banks and CH COPY presets in the User Setup library [Y1 p.6, 18] | Strip layout, SoftKeys and MIDI strips stored in Scenes, each safe-able [L1 p.78–80] |
| User profiles | Save and load user prefs; auto-load per DAW [A1 p.213] | Load / Save Presets [D1 p.76] (detail UNVERIFIED) | User Setup (per-user detail UNVERIFIED) | Up to 10 User Profiles with permissions, password and a User Scene [L1 p.60] |

## 2. What users love and why

1. **Custom fader layouts.** Monitor engineer Will Miller called the PM10's custom fader banks the most useful
   feature: he can "group with custom fader banks in a way that is logical to him" and leave the patch physically
   convenient (excerpt [Y6]). Sound On Sound on dLive Strip Assign: "drag and drop strips onto the bank of your choice.
   It's easy!" [L4]. Paul Maunder on S6: "Layout Mode allows for custom arrangements of faders to be created and recalled
   easily" [A4].
2. **Spill zones (VCA and folder spill).** Ben Hood (Platform Post): "I'm finding spill zones to be invaluable. Combined
   with layouts and the ability to quickly attention tracks, the S6 allows me to easily navigate sessions" [A5]. James
   Richmond: "On the left fader bank I have my folders and pressing one button has a folder's contents spill out to the
   right fader bank" [A4]. Graham Kirkman (S1): VCAs "locked to the furthest right faders and … constantly expanding and
   collapsing them, such a great feature" [A4]. Forum excerpt: on a 24-fader S6, any fader of a 128-channel session is one
   press away via VCA spill and spill zones [A7].
3. **The attention / selected channel.** Maunder: the attention fader "allows for any fader to be replicated to a
   central position" [A4]. Yamaha markets the "acclaimed Selected Channel interface" as the core of the surface [Y5].
4. **Macros.** Sound Design Live: "The 500 times that you save 2 seconds by using a macro to save your session will
   reduce your stress level", and recorded macros that boost vocal, reverb level, time and density together and then
   restore them, which he could not do by hand in the 5 s available [D4].
5. **Sends on faders.** Monitor engineer Silvinho Colling uses custom bays and SENDS ON FADER "almost all the time",
   plus User Defined Key shortcuts (excerpt [Y7]).
6. **Assignable soft keys with real feedback.** SOS: dLive has "26 soft keys that are fully assignable", "an extremely
   customisable console" [L4]. Avid ships soft keys whose icon, text and colour change with state, and makes appsets
   portable [A1 p.60, 68].
7. **Plug-in on knobs by clicking it.** Richmond: zones "respond to your mouse clicks in Pro Tools, spilling out plugin
   controls to a knob module just by clicking on the plugin" [A4].
8. **Rich metering.** Maunder: "The scrolling waveforms in the meter bridge are excellent" [A4]. Every vendor lets you
   choose the meter point and build custom meter views (§1F).
9. **Strips that stay put.** dLive freezing strips across layers and keeping them during spills (release notes and
   reference [L3][L1 p.83]); S6 Strip Lock [A1 p.93]. Evidence of user praise is weak: excerpts only, no first-hand quote.
10. **Per-strip key remapping per workflow.** S6 channel keys: one-press spill on post strips, rec/input on music
    strips [A3 p.7]. Manufacturer evidence only; no user quote found.

## 3. How we could do it on the D-Command

Legend: ✅ works with EUCON data we already decode · 🔶 needs bridge work, data mostly known · ⛔ needs data we do not
have yet. "App" = the planned SwiftUI app (`docs/gui-app-plan.md`).

**Hardware limits.** 24 faders (16 sidecar + 8 main). 6-character displays: names are cut to 6 characters and labels must
be written for 6. Fixed-colour LEDs (no RGB), so colour can only become position, blink or text. No touchscreen: the Mac
app does the editing and the console does the recall. Encoder rings have 15 LEDs. Each strip has 2 × 32-segment meters,
plus the main unit's 8 × 32-segment meter bridge (`docs/feature-checklist.md` §1 Meters).

**Data we have** (`docs/protocol-eucon.md`): the track list and order (`84`); names; selection (18) and focus (17);
fader, mute, solo and pan; folder open/closed (param 80) and hidden members of closed folders; track colour (param 27,
HYPOTHESIS); per-track level and GR meters (`9a`); soft keys with labels, lights and colours; EQ/DYN pages; the Sends
page; Inserts with plug-in parameter names, 8 per page (I1). **Data we lack:** per-strip knob sets (send levels/names
on strip encoders, N1); VCA membership; track type (UNVERIFIED whether EuControl sends it); meter point.

| # | Feature (from §2) | Feas. | D-Command + app mapping | Priority |
|---|---|---|---|---|
| 1 | Custom fader layouts with blank strips | ✅ | A layout is an ordered list of track refs or `blank`, per unit (sidecar 16, main 8, or both). Match tracks on recall like S6: by name, then position, because object ids change per connection and on Make Active. A blank strip parks its fader at the bottom, clears its displays and LEDs, ignores touch and shows no meter. Default profile: the D-Command's own Custom Faders **Tracks** mode (stock "Custom Groups", up to 8, p.126–127) recalls layouts 1–8, with the CF LEDs lit. The app builds layouts by drag and drop, or captures "what's banked now" (S6 double-tap Assign) | **P1** |
| 2 | Tap recall / hold store (Yamaha HOME key) | 🔶 | The layout key's tap recalls and its hold (≥ 0.8 s) stores the current bank as that layout. Display flashes `STORED`. Needs the gesture engine (#5) | P1 |
| 3 | Folder spill to a zone | 🔶 | Zone = the sidecar or the main unit (user choice). Selecting or double-pressing a folder's Select spills its members into the zone; the other unit stays put. Membership: tracks after the folder in list order that go hidden when it closes (I2 evidence; derive it once by toggling param 80, or keep it while open). Unspill with Esc or the same key; the zone's CF LEDs blink while spilled | P1 |
| 4 | VCA spill | ⛔ | Needs VCA membership from EuControl (not seen). The D-Command's Bypass/Spill on VCA masters (p.129) is the natural key once the data exists | P3 (capture first) |
| 5 | Programmable keys: tap / double / hold, macros | 🔶 | One gesture engine for every switch: tap, double (≤ 300 ms), hold (≥ 600 ms), each bound to an action list. Actions: EuControl soft key by label, bridge action (bank, layout, spill, mode), modifier + switch, delay (S6 Initial Delay), and the stock D-Command function. Shift/Option/Cmd/Ctrl give extra layers (S6 modifier locks). Default profile = stock behaviour, so double and hold slots stay empty except a few QoL additions (#2, #3, Sends double-press from `docs/roadmap.md`). A tap that has a double bound must wait out the window: bind doubles only where that latency is acceptable, never on Mute | **P1** |
| 6 | Programmable lights | ✅ | Each switch LED gets a light source: an EuControl soft-key light, a track state (mute, solo, rec, selected, folder open), a bridge mode (layout active, spill, zone banked) or a constant. Modes: on, off, inverted (dLive Invert LED), blink. No colour, so blink rate carries the meaning (S6 uses spill colours) | P1 |
| 7 | Attention strip and banking follows selection | ✅ | Option: banking follows the focused track (param 17), so the bank jumps to show it. Option: pin the focused track to one chosen main-unit strip (an S6-style attention fader) next to the EQ/DYN sections, which already follow focus | P2 |
| 8 | Sends on faders | 🔶 / ⛔ | 🔶 one track's sends A–H on the faders (Sends page, `docs/roadmap.md` 🔨). ⛔ the Yamaha/DiGiCo kind, where send X of every track goes on the faders (D-Command Flip): needs the per-strip knob-set capture (N1) | P1 (🔶 part), ⛔ part after N1 |
| 9 | Macro learn (DiGiCo Capture) | 🔶 | App "Record": press console switches, and the bridge logs the resolved actions (not raw bytes) into an action list for #5. Cheap once #5 exists | P3 |
| 10 | Per-strip key remap (S6 channel keys) | 🔶 | Strip switches (Input, Rec, Auto, Select…) are switches like any other in #5, so a profile can remap them, e.g. Input → spill on folder strips. Per track type needs track type (⛔ until seen), but per-folder works, because param 80 marks folders | P2 |
| 11 | Plug-in parameters on knobs | 🔶 | Already on the roadmap: custom maps from the I1 parameter names, auto-match by name, and a per-plug-in "main control" on the strip encoder. The S6 "click a plug-in in PT to put it on the knobs" already happens for EQ/DYN, which follow focus | P2 |
| 12 | Metering options | ✅ / 🔶 | Per-strip meter mode: L/R, level + GR (current mono default), GR only, off. Peak hold and clip-hold times in the bridge (DiGiCo has ballistics and hold settings). Main meter bridge sources: focused track + its GR, the 8 tracks of a chosen layout (S6 meter layouts), or masters. ⛔ meter point (pre/post) follows Pro Tools | P2 |
| 13 | Strip pin / freeze | ✅ | Pin a track to a strip so banking and spills pass it by (dLive freeze, S6 strip lock). Bridge-only. Gesture default: hold Select + Rec (D-Command has no Lock key; Tracks\|Lock shares a key) | P2 |
| 14 | Track colour as layout breaks | 🔶 | No colour on the hardware. Instead: auto-insert a blank strip between colour groups when banking (S6 "Display Breaks On Track Color", [A1 p.47]), and the app shows colours. Needs param 27 confirmed | P3 |
| 15 | Independent zone banking | ✅ | Bank/nudge the sidecar and the main unit independently while a modifier is held, or per preference (dLive Layer Link, S6 zone banking). The bridge already owns the strip → track offset | P2 |
| 16 | User profiles | ✅ | App-side JSON profiles (layouts, key bindings, meter modes, prefs). Default = stock D-Command + QoL. Import/export like S6 appsets. Auto-load per session needs the session name: whether EuControl sends it is UNVERIFIED | P2 |
| 17 | Scenes / recall safes | ⛔ / n/a | Pro Tools has no console scenes. The analogues are Memory Locations and Window Configurations via EuControl soft keys (✅ once the soft-key-by-label work lands) and the D-Command's own snapshot keys (checklist §4). Recall safe has no Pro Tools target | P3 |
| 18 | Sends/insert names on encoders | ⛔ | Encoder Sends/Inserts modes need N1, like #8 | P1 once captured |

**Suggested order:** #5 gesture and action engine → #6 lights → #1/#2 layouts → #3 folder spill → #8 Sends page →
#7, #12, #13, #15 → #11 plug-in maps → the rest. #5 comes first because layouts, spill and the QoL additions are all
actions bound to gestures, which matches the "no hardcoded per-command logic" principle (`docs/gui-app-plan.md`).

**6-character conventions:** layout names ≤ 6 characters (`DRUMS`, `VOX`); spilled strips show the member name, and the
zone's first display flashes the folder name; blank strips show nothing (not `------`), so gaps read as gaps.

## 4. Sources

Avid
- [A1] Avid S4/S6 Guide, software v2021.6 (page numbers are printed pages).
  https://resources.avid.com/SupportFiles/ProMixing/S4_S6_Guide_v2021.6.pdf
- [A2] What's New in Avid S4/S6 v2021.10 (Swap Layers).
  https://resources.avid.com/SupportFiles/ProMixing/Whats_New_in_S4_S6_v2021.10.pdf
- [A3] What's New in Avid S4/S6 v2022.12 (Channel Keys).
  https://resources.avid.com/SupportFiles/ProMixing/Whats_New_in_S4_S6_v2022.12.pdf
- [A4] Production Expert, "Experts Name Their Preferred Control Surface" (Maunder, Richmond, Kirkman quotes).
  https://www.production-expert.com/production-expert-1/experts-names-their-preferred-control-surface
- [A5] Audio Media International, "Platform Post Production upgrades with Avid" (Ben Hood quote).
  https://audiomediainternational.com/platform-post-production-upgrades-with-avid/
- [A6] Avid DUC, "S6 Tip o the Day" (excerpt only: auto-spill of attentioned VCA/folder to zones).
  https://duc.avid.com/showthread.php?p=2598337
- [A7] Gearspace, "S6 tips'n tricks" (excerpt only). https://gearspace.com/board/post-production-forum/1031727-s6-tipsn-tricks.html

DiGiCo
- [D1] SD & Quantum Software Reference Manual, Issue E, V1528 (printed pages).
  https://digico.biz/wp-content/uploads/2022/03/SD-Quantum-Software-Reference-Issue-E-V1528.pdf
- [D2] Quantum 338 / 338 Pulse data sheet. https://digico.biz/wp-content/uploads/2026/08/DiGiCo-Quantum-338-Pulse-Data-Sheet.pdf
- [D3] Quantum 5 data sheet (excerpt: 4 layers of 10 macro keys).
  https://digico.biz/wp-content/uploads/2020/08/DiGiCo-Quantum-5-Data-Sheet.pdf
- [D4] Sound Design Live, "Create an Explosion of Reverb for Magical Song Transitions" (SD5 macros).
  https://www.sounddesignlive.com/digico-sd5-macros-qlab-mute-hidden-channels-reverb/

Yamaha
- [Y1] RIVAGE PM V3 Supplemental Manual. https://data.yamaha.com/files/download/other_assets/0/1249480/rivage_pm_en_sm_v30_a1.pdf
- [Y2] RIVAGE PM V2.2 Supplemental Manual. https://data.yamaha.com/files/download/other_assets/3/1199353/rivage_pm_en_sm_v22_a0.pdf
- [Y3] RIVAGE PM Special Key Command List V4.0+.
  https://data.yamaha.com/files/download/other_assets/2/1224712/RIVAGE_PM_Special_Key_Command_List_V4.pdf
- [Y4] CS-R5 (PM5) Owner's Manual (rental-house mirror). https://cdn01.4wall.com/cms/rentals/files/f67ae2d4865116.pdf
- [Y5] RIVAGE PM10 / PM7 brochure (dealer mirror). https://shop.ccisolutions.com/StoreFront/jsp/pdf/rivage_pm10_pm7_brochure.pdf
- [Y6] Yamaha news, "Dual Yamaha PM10s for Manilow Tour" (excerpt only, HTTP 403).
  https://uk.yamaha.com/en/news_events/2017/0605_10_barrymanilow_dual.html
- [Y7] Yamaha news, "Rivage PM10 SILKening The Voice King of Brazil" (excerpt only, HTTP 403).
  https://europe.yamaha.com/en/news_events/2017/0209_10_voice_king_of_brazil.html
- [Y8] RIVAGE PM specs page (excerpt only: custom fader banks 6×5 per bay, UDK 12×4, user defined knobs).
  https://usa.yamaha.com/products/proaudio/mixers/rivage_pm/specs.html

Allen & Heath
- [L1] dLive Firmware Reference Guide V1.9 (dealer mirror; printed pages).
  https://impact-even.com/userfiles/files/telechargement/sonorisation/allen&heath_s3000_manuel.pdf
- [L2] dLive Release Notes V2.02 (covers V2.00 Actions, Strip Assign Libraries).
  https://www.allen-heath.com/content/uploads/2024/10/dLive-Release-Notes-V2.02.pdf
- [L3] dLive Release Notes V2.00 (covers V1.90: Freeze In Layers, custom rotaries, SoftKey additions).
  https://cdck-file-uploads-us1.s3.dualstack.us-west-2.amazonaws.com/flex002/uploads/allenheathdigitalcommunity/original/2X/7/7cd7adbf74a7b344c7e585c855eb14f5b6f2a6ef.pdf
- [L4] Sound On Sound, "Allen & Heath dLive" review. https://www.soundonsound.com/reviews/allen-heath-dlive
- [L6] Mixonline, Avantis Solo review part 2 (Freeze key on Avantis, used only to flag the dLive gesture as unverified).
  https://www.mixonline.com/technology/reviews/consoles/allen-heath-avantis-solo-review-part-2

Project
- `docs/protocol-eucon.md` (available EUCON data), `docs/roadmap.md`, `docs/feature-checklist.md`, `docs/gui-app-plan.md`.
