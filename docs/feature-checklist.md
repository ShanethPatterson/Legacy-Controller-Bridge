# D-Command → EUCON bridge: feature checklist

Source: `docs/D-Command_Guide.pdf` (pages are printed numbers; PDF page = printed + 6).
Format: `status` **priority** feature — what it does — page.

Status: ✅ working in the bridge · 🔶 protocol known, not bridged · ⬜ not started.
Priority: **P1** mainstay (used constantly while mixing) · **P2** common · **P3** niche/rare.

## 1. Channel strips

### Fader, touch, switches
- ✅ **P1** Motorized touch fader — track volume, both ways, dB-matched taper — p.41
- ✅ **P1** Fader touch — starts automation write; motor yields while touched — p.41
- ✅ **P1** Option + touch fader — reset volume to 0 dB — p.47
- ⬜ **P1** Fader touch dB readout — channel display shows volume in dB while touched — p.40
- ✅ **P1** Mute switch — toggle mute, LED solid when muted — p.40
- ✅ **P1** Implicit mute — Mute LED flashes when muted by another track's solo — p.40
- ✅ **P1** Solo switch — toggle solo, follows PT latch preference — p.40
- ✅ **P1** Select switch — select track; latching or exclusive multi-select — p.40, 109
- ⬜ **P2** Shift + Select — select a contiguous range of tracks — p.109
- ⬜ **P2** Cmd + Solo — solo safe, Solo flashes once — p.40
- ⬜ **P1** Record Enable — arm track; flashes when stopped, solid while recording — p.39
- ⬜ **P2** Cmd + Rec — record safe — p.39
- ⬜ **P2** Input Monitor switch — Auto Input / Input Only, lit = Input Only — p.39
- ⬜ **P1** Channel Auto switch — cycle Write/Touch/Latch/Read/Off; Shift = backward — p.40, 113
- ⬜ **P2** Channel Trim switch — toggle Trim variant of current auto mode — p.40
- ⬜ **P2** GRP LED — track is in an active mix/edit group — p.41
- ⬜ **P2** AutoMatch arrow LEDs — direction to move fader to match automation — p.41
- ⬜ **P3** CF LED — strip is in a Custom Fader mode — p.41
- ⬜ **P2** Set to Default + Select — reset volume to 0 dB — p.47

### Channel display
- ✅ **P1** Track name — channel display shows track name — p.40
- ⬜ **P2** Display modes — Name, Group/Name, Track#/Name, Headroom, Level — p.40, 47
- ⬜ **P3** Inverted display — marks an inactive channel — p.40

### Encoders and their displays
- ⬜ **P1** Encoder 6-char display — parameter name, value while touched/moved — p.36
- 🔶 **P1** Encoder LED ring (15 LEDs) — send, pan, plug-in values; track level in Flip — p.36
- ⬜ **P1** Pan mode — encoders show pan (default view); multichannel pan pages — p.38
- ⬜ **P1** Sends mode — send names A–J in pairs; knob = send level — p.39
- ⬜ **P1** Strip Page Up/Down — page encoder pairs; LEDs show more pages exist — p.37
- ⬜ **P1** Send B/M/P — mute send (Mute mode) or toggle pre/post (Pre mode) — p.36, 111
- ⬜ **P2** Send Mute / Pre LEDs — red = send muted, green = pre-fader — p.36
- ⬜ **P2** Send Pan mode — encoder Select on send: fader = level, knob = send pan — p.36, 39
- ⬜ **P3** Send FMP link — B/M/P in Send Pan mode links send pan to main pan — p.39
- ⬜ **P1** Inserts mode — plug-in names A–J in pairs; B/M/P bypasses plug-in — p.37, 111
- ⬜ **P2** Bypass/Spill — bypass all inserts / mute all sends / spill VCA slaves — p.38
- ⬜ **P2** Encoder Select on insert — focus plug-in on strip or Custom Faders — p.28, 56
- ⬜ **P2** Ctrl + encoder Select — open/close that plug-in (or Output) window — p.37, 38
- ⬜ **P2** Clip indication — Inserts/Sends switch flashes, encoder clip LED red — p.36, 84
- ⬜ **P2** VCA Master encoders — slave volume, meter, mute, focus; Page for more — p.35–37
- ⬜ **P3** Ctrl+Cmd + encoder Select — toggle plug-in active/inactive — p.57
- ⬜ **P3** Shift+Cmd + Select / B/M/P — copy/paste plug-in settings — p.58
- ⬜ **P3** Cmd + Page Up/Down — next/previous plug-in preset — p.57
- ⬜ **P3** Ctrl + Page Up/Down — next/previous plug-in map preset — p.60
- ⬜ **P3** Mic Pre mode (Inserts+Pan) — PRE gain, phantom, pad, HPF, polarity — p.36–38
- ⬜ **P3** Instrument mode (Inserts+Sends) — MIDI volume, pan, mute, velocity meter — p.37
- ⬜ **P3** I/O view (hold Sends) — show/rename track input and output paths — p.106–107
- ⬜ **P3** Bus / I/O interrogation — touch encoder; matching tracks' Select flashes — p.107–108
- ⬜ **P3** Off-bank interrogation — Bank/Nudge flash toward off-bank matches — p.107

### Meters
- 🔶 **P1** Channel meters — dual 32-segment, red clip LED, pre/post per pref — p.103, 30
- 🔶 **P2** Gain reduction on channel meters — dyn GR drawn top-down (GrChan) — p.89, 130
- ⬜ **P2** Main Unit output meter bridge — 8 × 32-seg: outputs or focused track — p.103, 30
- ⬜ **P3** Encoder-ring meters — send, insert, VCA slave levels on rings — p.30
- ⬜ **P3** Reference level LED — fixed LED at −14/−18/−20 dB — p.104

### Flip
- ⬜ **P2** Flip switches (one per encoder row) — swap encoder↔fader, Select, Mute, display — p.43, 112
- ⬜ **P3** Assign while flipped — change insert/send from fader + Select/Mute — p.112

## 2. Global / master controls

### Banking and nudge
- ⬜ **P1** Bank Left/Right — move strips by the surface width — p.80
- ⬜ **P1** Nudge Left/Right — move strips one channel — p.80
- ⬜ **P2** Hold Nudge/Bank + wheel — scroll strips continuously — p.77
- ⬜ **P2** Cmd + Nudge/Bank — move track focus by 1 / 8 channels — p.80, 109

### Modes and modifiers
- ⬜ **P1** Modifier keys — Shift, Ctrl, Option, Cmd on every unit — p.10, 42
- ⬜ **P1** Select/Focus mode switch — Select = select tracks, Focus = focus channel — p.46
- ⬜ **P1** Solo Clear — clear all solos; flashes while any solo — p.48
- ⬜ **P1** Escape — exit modes, cancel dialogs; flashes when usable — p.46
- ⬜ **P2** Display Mode switch — cycle channel display modes — p.47
- ⬜ **P2** Suspend Groups — suspend all groups; flashes while suspended — p.48
- ⬜ **P2** Switch Mode — send B/M/P = Mute or Pre; indicator LEDs — p.45
- ⬜ **P2** Show Values — tap toggles / hold shows values on encoder displays — p.45
- ⬜ **P3** Switch Info — show B/M/P function on encoder displays — p.45

### Do To All / Do To Selected / Default
- ⬜ **P1** Do To All / Do To Selected — next action (tap), held, or latched (double) — p.46
- ⬜ **P1** DTA/DTS + Mute/Solo/Rec/Auto/Select — apply across all/selected tracks — p.46
- ⬜ **P2** DTA/DTS + strip mode switch — set Pan/Inserts/Sends view on all strips — p.47
- ⬜ **P2** Set to Default — reset visible params (vol, pan, send, plug-in) — p.47
- ⬜ **P3** DTA/DTS + assign/activate/mic pre — bulk assignments and toggles — p.46–47

### Session management and utility switches
- ⬜ **P2** Undo / Redo — run PT Undo / Redo — p.84
- ⬜ **P2** Save — lit when dirty; press twice to save — p.84
- ⬜ **P2** Clear Clip + Plug-In Clip LED — clear all clip indicators — p.84
- ⬜ **P3** Go To — focus a track by position number — p.84, 109
- ⬜ **P3** All Notes Off / Publish — MIDI panic / DigiDelivery — p.84

### Assign, Make Inactive, Multi-Mode
- ⬜ **P3** Assign Inputs/Outputs/Sends/Inserts — assign via encoder menu drill-down — p.51–52, 105
- ⬜ **P3** Assign Matrix — 2×8 encoder grid for insert/send/I/O assignment — p.117–124
- ⬜ **P3** Make Inactive modes — deactivate tracks, inputs, outputs, sends, inserts — p.52–53, 108
- ⬜ **P3** Multi-Mode / Machine switch — switch the surface between two PT systems — p.81

## 3. Transport and navigation

### Transport keys
- ⬜ **P1** Play / Stop / Rewind / Fast Forward / Record — PT transport — p.75
- ⬜ **P1** Loop Playback switch — toggle loop playback, lit when on — p.78
- ⬜ **P2** FF/Rew latch — hold one, tap the other — p.75
- ⬜ **P2** Master Record Enable — arm/disarm all audio tracks — p.77
- ⬜ **P2** QuickPunch / TrackPunch — toggle record modes — p.78
- ⬜ **P2** Go To Start / Go To End — locate session start / end — p.79
- ⬜ **P2** Back / Back & Play — step back (Option = forward) by Back amount — p.79
- ⬜ **P2** Pre-Roll / Post-Roll — toggle pre/post-roll when Audition is off — p.78
- ⬜ **P3** Audition mode — Pre/Mark In/Mark Out/Post play around selection — p.78–79
- ⬜ **P3** Instant Playback — prime playback / record pause — p.79
- ⬜ **P3** Online / Transport Master / MIDI Merge LED — sync and machine control — p.75, 78

### Locate, scrub, shuttle, wheel
- ⬜ **P2** Scrub mode — wheel scrubs audio — p.77
- ⬜ **P2** Shuttle mode — wheel shuttles the cursor — p.77
- ⬜ **P2** Mark In / Mark Out — set selection during play or with wheel — p.76, 79
- ⬜ **P2** Wheel modifiers — Opt h-scroll, Shift v-scroll, Cmd h-zoom, Cmd+Opt v-zoom — p.76
- ⬜ **P2** Edit/Timeline switch + Link — transport follows edit or timeline selection — p.50, 75
- ⬜ **P3** Trim/Scrub — scrub to a point, then trim to it — p.77
- ⬜ **P3** Hold window switch + wheel — move PT windows on screen — p.76

### Counters
- ⬜ **P1** Main Time Scale (7-segment) — mirrors PT main counter — p.103
- ⬜ **P2** Main Counter switch + format LEDs — cycle Bars/Min:Sec/TC/Feet/Samples — p.50, 103

### Markers, zoom, edit
- ⬜ **P2** Memory Locations (Soft Keys) — recall, create, edit, delete markers — p.88, 94
- ⬜ **P2** Zoom mode — arrows zoom; Opt+Zoom = selection; double = whole session — p.80
- ⬜ **P2** Navigate mode — arrows move cursor between tracks / clips / transients — p.80
- ⬜ **P2** Zoom Presets 1–5 — recall; Cmd + preset stores — p.80
- ⬜ **P2** Edit Modes soft keys — Shuffle, Spot, Slip, Grid; Tab to Transients — p.87
- ⬜ **P2** Edit Tools soft keys — Zoom, Trim, Select, Grab, Scrub, Pencil, Smart — p.88
- ⬜ **P2** Edit Function soft keys — cut/copy/paste/clear, separate, consolidate, etc. — p.87
- ⬜ **P3** Arrows in text fields — edit on-screen counters and fields — p.80
- ⬜ **P3** Track Size Up/Down — change height of selected tracks — p.93
- ⬜ **P3** Footswitches — play, record, or talkback — p.19, 139

## 4. Automation
- ⬜ **P1** Automation Mode switches — Write/Touch/Latch/Trim/Read/Off: show and set — p.49, 113
- ⬜ **P1** Set mode for tracks — hold mode + Select, or DTS/DTA + mode — p.49, 113
- ⬜ **P1** Automation mode LEDs — WR/TC/LT red, TM yellow, RD green; flash states — p.41
- ⬜ **P1** Automation Enable — Volume, Pan, Mute, Send Vol/Pan/Mute, Inserts — p.45
- ⬜ **P1** Automation Suspend — suspend all; Cmd = Trim only; flashes — p.48, 113
- ⬜ **P2** Write To All/Start/End/Punch/Next — manual; Ctrl = on stop; Opt+Ctrl = sticky — p.43–44
- ⬜ **P2** AutoMatch — soft key, Opt + channel Auto, Cmd per control type — p.91, 115–116
- ⬜ **P2** Encoder / section Auto LEDs — green read, yellow armed, red writing — p.36, 62
- ⬜ **P2** Enable Parameters switch — touch plug-in controls to auto-enable — p.53
- ⬜ **P2** Cmd+Ctrl + touch — show that control's automation lane on screen — p.113
- ⬜ **P2** Join / Auto Join — resume writing after an interrupted pass — p.91–92, 115
- ⬜ **P3** Automation Safe mode — safe tracks (Select) and plug-ins/sends (B/M/P) — p.54, 111
- ⬜ **P3** Cmd+Ctrl+Opt + touch — toggle plug-in param automation — p.53, 58
- ⬜ **P3** Preview / Punch / Suspend Preview — Cmd+Off etc. — p.113–114
- ⬜ **P3** Capture / Punch Capture / 48 snapshots — store and recall automation states — p.86, 114–115
- ⬜ **P3** Snap Back — end pass, return to prior values — p.92
- ⬜ **P3** Write/Trim/Glide To Current / All Enabled — soft keys — p.93
- ⬜ **P3** Copy To Send, Thin, Coalesce/Clear Trim, Suspend Trim — soft keys — p.92
- ⬜ **P3** Automation prefs — LchStp, MmtTch, PlgAut, SndTrm, TrmCols, WrtWrn, Match/Glide Time — p.93

## 5. Focus channel and Custom Fader modes
Note: the bridge's EQ/DYN sections currently follow EuControl's focused plug-in, not the console's focus.
- ⬜ **P1** Focus a track — Select in Focus mode loads its first dyn/EQ plug-ins — p.40, 56, 109
- ⬜ **P2** Ctrl+Shift + Select — focus a track while staying in Select mode — p.109
- ⬜ **P2** Focus Channel display — focused track, or CF group/plug-in name — p.48
- ⬜ **P2** CF Plug-In mode — all params of focused plug-in on CF strips + meters — p.48, 129
- ⬜ **P2** Bank/Cycle — cycle plug-ins on focused channel; bank CF channels — p.49
- ⬜ **P2** CF Window switch — open/close the shown plug-in's window — p.49
- ⬜ **P2** CF Groups mode — recall Mix/Edit groups to CF strips; create/edit/delete — p.48, 127–128
- ⬜ **P2** VCA spill — Bypass/Spill on VCA Master spills slaves to CF — p.129
- ⬜ **P3** CF Lock — keep plug-in when focus changes — p.49
- ⬜ **P3** Expanded Plug-In view — Bypass/Compare/Safe/AutoEn; multi-mono streams — p.130
- ⬜ **P3** Custom Groups — up to 8 surface-only track arrangements — p.126–127
- ⬜ **P3** CF Tracks mode — all tracks of one type to CF strips — p.48, 129
- ⬜ **P3** CF Flip — Ctrl + Flip flips CF encoder rows — p.131
- ⬜ **P3** Map / Map modes — map encoders or plug-in params to CF faders — p.131–132
- ⬜ **P3** Plug-in Learn mode / .pim maps — custom maps, import/export — p.59–60, 132
- ⬜ **P3** HEAT controls — master and per-channel HEAT via CF and Inserts — p.110

## 6. Dynamics section
- ✅ **P1** Six knobs — Knee/Hyst/Q, Ratio/Range/Freq, Attack/Q, Release/Freq, Gain/Hold/Input, Thresh/Output — p.62–63
- ✅ **P1** Knob rings + value display — value shown while a knob is touched — p.64
- ⬜ **P2** Display idle text — focused plug-in name by default — p.64
- ⬜ **P1** Bypass switch — bypass the plug-in — p.66
- ⬜ **P2** Function indicators — show which function each knob has now — p.62–63, 66
- ⬜ **P2** Cycle — next dynamics plug-in on focused channel (incl. No Insert) — p.66
- ⬜ **P2** Page — next page of controls; lit on multi-page plug-ins — p.66
- ⬜ **P2** Window — open/close focused plug-in window — p.66
- ⬜ **P2** External Key / Key Listen — sidechain on, audition key; lit when on — p.66
- ⬜ **P2** Output meter + Clip, Gain Reduction meter — comp/lim and exp/gate scales — p.67
- ⬜ **P3** Compare — toggle plug-in Compare — p.66
- ⬜ **P3** Automation / Auto Safe — enable params by touch; safe plug-in automation — p.66
- ⬜ **P3** Lock — keep plug-in when focus changes — p.64
- ⬜ **P3** Save / Save As — save plug-in settings — p.64
- ⬜ **P3** Channel Select L C R Ls Rs LFE + Master Link + Select/Link/Bypass — multi-mono — p.64–65

## 7. EQ section
- ✅ **P1** Freq and Gain encoders — per band column — p.69–70
- ✅ **P1** Q encoders — band Q (LMF/HMF via shared-slot toggle) — p.69–70
- ✅ **P1** Knob rings + value display — value shown while a knob is touched — p.71
- ⬜ **P2** Display idle text — focused plug-in name by default — p.71
- ⬜ **P1** Filter In switches — engage/bypass each band — p.69–70
- ⬜ **P1** Bypass switch — bypass the plug-in — p.73
- ⬜ **P2** Notch/Shape + Notch/Shelf LEDs — LF/HF filter type — p.69–70
- ⬜ **P2** Page + band LEDs — choose bands on multi-band plug-ins — p.68
- ⬜ **P2** HMF Input/Output level — HMF top/middle as in/out level on some plug-ins — p.70
- ⬜ **P2** Cycle — next EQ plug-in on focused channel — p.73
- ⬜ **P2** Window — open/close focused plug-in window — p.73
- ⬜ **P2** Output meter + Clip — plug-in output level — p.73
- ⬜ **P3** Compare / Automation / Auto Safe / Lock / Save / Save As — as Dynamics — p.71–73
- ⬜ **P3** Channel Select + Master Link + Select/Link/Bypass — multi-mono — p.71–72

## 8. Monitoring, Soft Keys, window controls

### Monitor section (XMON)
The manual lists "Standalone mode for monitoring without Pro Tools" (p.3). Check whether these need the host at all before building them.
- ⬜ **P2** Control-room level / Dim / Mute / Mono — main monitor controls — p.96, 101–102
- ⬜ **P2** Source select + Sum — Main, Surround, Stereo 1–3 — p.96
- ⬜ **P2** Output select — Main / Alt / Mini speakers — p.96
- ⬜ **P2** Talkback — momentary or latched (double-press) — p.50, 100
- ⬜ **P3** Input / output / channel / mono trims — p.96, 98, 102
- ⬜ **P3** Output channel solo/mute — L C R Ls Rs LFE — p.98
- ⬜ **P3** Cue / headphone / studio LS — sources, outputs, talkback assign — p.97
- ⬜ **P3** AFL / PFL + Broadcast — solo-bus modes — p.99
- ⬜ **P3** Listen mics, Auto Talkback, talkback level — p.100–101
- ⬜ **P3** Calibration (dB SPL) — p.101

### Window management
- ⬜ **P2** Mix / Edit switches — bring window to front — p.83
- ⬜ **P2** Plug-In switch — open/close targeted plug-ins; Opt = close all — p.56, 83
- ⬜ **P3** Transport, Mem Loc, Pan, Mic Pre, Workspace, MIDI Event List switches — p.83
- ⬜ **P3** Shift-open / Opt-swap multiple plug-in windows — p.57

### Soft Keys
- ⬜ **P2** Default page — session name, bit depth, rate, file type, TC rate; Delay Comp — p.85
- ⬜ **P2** Dialog Escape / Enter — soft keys confirm/cancel PT dialogs — p.85
- ⬜ **P2** Cmd + lit mode switch — return to top-level soft key page — p.85
- ⬜ **P3** Management pages — Snapshot, Group, Track, Playlist, Window — p.86–87
- ⬜ **P3** Audio Files / MIDI / Show-Hide pages — p.88–89
- ⬜ **P3** User soft keys — custom set from other pages — p.89
- ⬜ **P3** Window Configurations — recall/create/edit/delete — p.94

## 9. Utility and preferences
Utility mode also runs offline (p.133); much of it may be console firmware.

### Preferences that change behavior (Console Prefs soft keys)
- ⬜ **P2** TchVal — touch shows values On / Off / NoVol — p.27, 90
- ⬜ **P2** Select — Select switch latch vs exclusive — p.27, 90
- ⬜ **P2** GrChan — channel meters show dynamics gain reduction — p.89
- ⬜ **P2** Meters Pre/Post — channel metering point — p.30, 89
- ⬜ **P2** FCStrp — duplicate focused channel next to Global Controls — p.90, 110
- ⬜ **P2** Rotary — encoder Fixed / Vel-Slow / Med / Fast / Fine — p.29, 90
- ⬜ **P2** Faders — turn motors off — p.26, 91
- ⬜ **P3** SoloFc — soloed track becomes focused — p.90, 110
- ⬜ **P3** ChanPI — focus plug-ins on strips vs Custom Faders — p.28, 91
- ⬜ **P3** PIDef — CF plug-in view: Name / Expanded / Fader — p.28, 90
- ⬜ **P3** ChanWn — auto-open plug-in/send windows — p.29, 56
- ⬜ **P3** ApTrgt — clicking an insert/send on screen focuses its track — p.29, 90
- ⬜ **P3** CtrMtr / SndMtr / InsMtr / VCAMtr / RefLvl — meter options — p.30, 89
- ⬜ **P3** BnkJus / FilBnk — bank justification, fill strips when banking — p.26, 91
- ⬜ **P3** Encod — encoder order top-down vs bottom-up — p.29, 90
- ⬜ **P3** CF prefs — CFJus, CFPlug/CFGrp/CFTyp, CFTrks, FillCF — p.27–28, 91
- ⬜ **P3** Other — 2KbPan, EncVCA, Trk/Ed, Brdcst, Assign Matrix prefs, LrnTch, PI map import/export — p.90–91

### Utility mode (hardware)
- ⬜ **P2** Sleep — LEDs dim after 1–59 min / 1–12 h / Off — p.139
- ⬜ **P3** Brightness — display brightness 0–127 — p.138
- ⬜ **P3** Contrast — overall and per-row contrast, invert — p.139
- ⬜ **P3** Fader Recal — recalibrate, re-engage overheated faders — p.137
- ⬜ **P3** System info / Name / Tests / Factory reset — p.134–138

## Top P1 gaps (by impact)
1. Bank / Nudge — strips are fixed to tracks 1–24 today (p.80)
2. Transport keys: Play/Stop/Rew/FF/Record + Loop (p.75, 78)
3. Channel meters — protocol known, bridge it (p.103)
4. Strip encoders: Pan/Sends/Inserts views, encoder displays, rings, Page Up/Down (p.36–39)
5. Send B/M/P mute/pre and plug-in bypass on strips (p.36, 111)
6. Automation: channel Auto switch, mode LEDs, global mode switches, Enable, Suspend (p.40–41, 45, 49)
7. Record Enable on strips (p.39)
8. Main Time Scale counter (p.103)
9. Fader-touch dB readout on the channel display (p.40)
10. Modifiers, Do To All / Do To Selected, Solo Clear, Escape (p.42, 46, 48)
11. Focus model: Select/Focus switch drives the EQ/DYN sections (p.46, 109)
12. EQ Filter In and EQ/DYN Bypass switches (p.66, 69–73)
