# D-Command main-unit switch map (address → printed label)

Documentation only. Addresses are `a/b` hex as on the wire (D-CMD-M); the console's switch test mode shows the same
address as `rgn`/`id` in decimal (`docs/protocol-dcommand.md`, "Console switch test mode").

**Method.** The 16:08–16:10 sweep (`protocol-dcommand.md`, "Main-unit button sweep") lists every main-unit switch in the
order pressed, panel by panel. Each panel's press order was matched against the panel artwork in the manual
(`docs/D-Command_Guide.pdf`: main-unit top panel p.7, channel strip p.35, Global Controls p.42, Dynamics p.64–66,
EQ p.71–73, Transport p.75, Window/Session/Soft Keys p.83–85, Nudge/Bank and Zoom p.80; Timeline/Assign/Make Inactive/
Plug-in Auto Enable from the p.7 panel art). The manual is the 2011 revision; the user's console may differ in detail.

**Status rule.**
- **CONFIRMED**: the address matches a test-mode reading, or an address `protocol-dcommand.md`/`bridge/constants.py`
  already marks CONFIRMED (capture + narration).
- **HYPOTHESIS**: label assigned from layout order only. "HYPOTHESIS (strong)" = layout order *and* an independent source
  (earlier narrated survey, a PT-driven LED, or S2 behaviour) agree, but no test-mode reading yet.

"order n/N" = n-th press of N in that panel's sweep, matched to the n-th switch in reading order (left→right, top→bottom)
unless stated otherwise.

## Channel strip (per M strip, `a` = `00`–`07`; manual p.35)

Sweep: `12 18, 13 19, 21 20, 26 23, 27 22` (pairs per row), touches `0c 0d`. Layout: two encoder blocks (Sel | B·M·P),
then the 2×3 mode block (Pg Dn | Pg Up, Inserts | Pan, Byp·Spil | Sends). Count 10 = 10.

| Address | Label | Status | Basis |
|---|---|---|---|
| `12` | Encoder 1 (top) Sel | HYPOTHESIS | order 1/10, p.35 |
| `18` | Encoder 1 B·M·P | HYPOTHESIS | order 2/10 |
| `13` | Encoder 2 (bottom) Sel | HYPOTHESIS | order 3/10 |
| `19` | Encoder 2 B·M·P | HYPOTHESIS | order 4/10 |
| `21` | Pg Dn | CONFIRMED | test mode rgn 7 id 33 (strip 24) |
| `20` | Pg Up | HYPOTHESIS | order 6/10 |
| `26` | Inserts | HYPOTHESIS | order 7/10 |
| `23` | Pan | HYPOTHESIS | order 8/10 |
| `27` | Byp·Spil (Bypass/Spill) | HYPOTHESIS | order 9/10 |
| `22` | Sends | HYPOTHESIS | order 10/10 |
| `0c` | Encoder 1 knob touch | HYPOTHESIS | sweep "encoder touch", top first |
| `0d` | Encoder 2 knob touch | HYPOTHESIS (strong) | PT pan rings drawn at `0d` on every strip |
| `42` | Rec | CONFIRMED | survey 15:33–15:46 (strip 1) |
| `4e` | Input (monitor) | CONFIRMED | survey 15:33–15:46 |
| `43` | Select | CONFIRMED | test mode rgn 0 id 67 (strip 17) |
| `44` | Solo | CONFIRMED | test mode rgn 0 id 68 |
| `45` | Mute | CONFIRMED | S8 capture |
| `46` | Auto | CONFIRMED | survey 15:33–15:46 |
| `4c` | Trim | CONFIRMED | test mode rgn 7 id 76 (strip 24) |

Function-block switches (`42`–`4e`) were not part of the sweep; listed for completeness.

## Global controls, upper panel (`a=10`; manual p.42–45)

Layout top→bottom: Flip; AUTO WRITE TO (Start / All, Current / End, AllEnab); Flip; AUTO ENABLE (Inserts / Vol, Snd Vol /
Pan, Snd Pan / Mute, Snd Mute); SW MODE (Mute•Pre toggle) / Sw Info, Show Val. **17 switches, 16 addresses swept.**
The user's narration for these groups ("Page down/up, Inserts, Pan, Bypass, Spill", "Focus channel…", "Strip mode
button") does not match this panel's printed labels; it appears to lag the presses. The assignment below follows the
sweep grouping, not the narration.

| Address | Label | Status | Basis |
|---|---|---|---|
| `10/04` | Flip (encoder row 1) | HYPOTHESIS | first of group `04 1a 1b 1c 1e 05`; `04`/`05` adjacent = the two Flips |
| `10/1a` | Auto Write To: Start | HYPOTHESIS | order 2/6 |
| `10/1b` | Auto Write To: All | HYPOTHESIS | order 3/6 |
| `10/1c` | Auto Write To: Current | HYPOTHESIS | order 4/6 |
| `10/1e` | Auto Write To: End **or** AllEnab | HYPOTHESIS | order 5/6; `1d` missing (see Doubts) |
| `10/05` | Flip (encoder row 2) | HYPOTHESIS | order 6/6 |
| `10/13` | Auto Enable: Inserts | HYPOTHESIS | order 1/7 of `13 14 16 18 15 17 19` |
| `10/14` | Auto Enable: Vol | CONFIRMED | test mode rgn 16 id 20 (so the panel was pressed column-wise) |
| `10/16` | Auto Enable: Pan | HYPOTHESIS (strong) | column-wise; LED flashed during Write |
| `10/18` | Auto Enable: Mute | HYPOTHESIS (strong) | column-wise; LED flashed during Write |
| `10/15` | Auto Enable: Snd Vol | CONFIRMED | test mode rgn 16 id 21 |
| `10/17` | Auto Enable: Snd Pan | HYPOTHESIS | column-wise |
| `10/19` | Auto Enable: Snd Mute | HYPOTHESIS | column-wise |
| `10/10` | SW Mode (Mute/Pre) | HYPOTHESIS | "middle section" order 1/3; also the switch pressed ×3 at sweep start (a toggle) |
| `10/11` | Sw Info | HYPOTHESIS | order 2/3 |
| `10/12` | Show Val | HYPOTHESIS | order 3/3 |

Auto Enable: the press order `13 14 16 18 15 17 19` read **column-wise** (Inserts, then left column Vol/Pan/Mute, then
right column Snd Vol/Snd Pan/Snd Mute) gives row pairs `14/15`, `16/17`, `18/19` — a regular address grid — and puts the
three track-level enables on the three LEDs PT flashed in Write. Strict row-wise reading would give `14` Vol, `16` Snd Vol,
`18` Pan, `15` Snd Pan, `17` Mute, `19` Snd Mute; rejected as less regular, not disproved.

## Global controls, lower panel (`a=10`; manual p.42, 46–49)

Layout: Esc; Mode (Sel/Focus); Solo Clear; Do To Sel | Do To All; Display Mode | Set To Default; Susp Grps | Auto Susp;
Focus Channel display; CUSTOM FADERS (Groups | Map, Tracks | Lock, Plug-In | Win, Bank/Cycle); AUTO MODE (Write | Trim,
Touch | Read, Latch | Off); Talkback. Sweep `2c 2d 2e 1f 20 30 21 22 31`, `34`–`3a`, `3b`–`40`: 22 = 22 (Talkback not swept).
All three anchors (`2e`, `1f`, `20`) sit exactly where reading order puts them.

| Address | Label | Status | Basis |
|---|---|---|---|
| `10/2c` | Esc | HYPOTHESIS (strong) | order 1/9; `10/2c` LED flashed after a PT error (manual p.46: Esc flashes when a dialog can be cancelled) |
| `10/2d` | Mode (Sel/Focus) | HYPOTHESIS | order 2/9 |
| `10/2e` | Solo Clear | CONFIRMED | survey 15:33–15:46; order 3/9 agrees |
| `10/1f` | Do To Sel | CONFIRMED | survey; order 4/9 agrees |
| `10/20` | Do To All | CONFIRMED | survey; order 5/9 agrees |
| `10/30` | Display Mode | HYPOTHESIS | order 6/9 |
| `10/21` | Set To Default | HYPOTHESIS | order 7/9 |
| `10/22` | Susp Grps | HYPOTHESIS | order 8/9 |
| `10/31` | Auto Susp | HYPOTHESIS | order 9/9 |
| `10/34` | CF Groups | HYPOTHESIS | order 1/7 |
| `10/35` | CF Map (row-wise) / Tracks (column-wise) | HYPOTHESIS | order 2/7 |
| `10/36` | CF Tracks (row-wise) / Plug-In (column-wise) | HYPOTHESIS | order 3/7 |
| `10/37` | CF Lock (row-wise) / Map (column-wise) | HYPOTHESIS | order 4/7 |
| `10/38` | CF Plug-In (row-wise) / Lock (column-wise) | HYPOTHESIS | order 5/7 |
| `10/39` | CF Win | HYPOTHESIS (strong) | order 6/7 either way; S2: pressing `10/39` toggled the plug-in window and drove `1a/10`, `1b/10` (EQ/DYN Window) and `1d/0b` (Plug-In window) LEDs |
| `10/3a` | CF Bank/Cycle | HYPOTHESIS | order 7/7 |
| `10/3b` | Auto Mode Write | CONFIRMED | survey press order |
| `10/3c` | Auto Mode Trim | CONFIRMED | survey |
| `10/3d` | Auto Mode Touch | CONFIRMED | survey |
| `10/3e` | Auto Mode Read | CONFIRMED | survey |
| `10/3f` | Auto Mode Latch | CONFIRMED | survey |
| `10/40` | Auto Mode Off | CONFIRMED | survey |

Not swept: Talkback (bottom of the column).

## Dynamics section (`a=1b`; manual p.64–66)

Layout: row 1 Lock, Save, L, C, R; row 2 Save As, Ls, LFE, Rs; row 3 Link (Master Link), Sel•[mode]•Link toggle (Bypass
LED below it); then Ext Key, Key Lstn, Auto, Safe; Compare, Window; Cycle, Bypass, Page. **20 = 20**, reading order
row-wise, consistent with both test-mode anchors (`02`, `05`) and with the 13:13 narrated survey for every code it named.

| Address | Label | Status | Basis |
|---|---|---|---|
| `1b/04` | Lock | HYPOTHESIS (strong) | order 1/20; 13:13 survey "lock" |
| `1b/08` | Save | HYPOTHESIS (strong) | order 2/20; survey "save" |
| `1b/07` | Ch Select L | HYPOTHESIS (strong) | order 3/20; survey "L" |
| `1b/09` | Ch Select C | HYPOTHESIS (strong) | order 4/20; survey "C" |
| `1b/0b` | Ch Select R | HYPOTHESIS (strong) | order 5/20; survey "R" |
| `1b/03` | Save As | HYPOTHESIS (strong) | order 6/20; survey "save as" |
| `1b/0c` | Ch Select Ls | HYPOTHESIS (strong) | order 7/20; survey "LS" |
| `1b/0d` | Ch Select LFE | HYPOTHESIS | order 8/20 (survey's "surround format" label superseded) |
| `1b/0e` | Ch Select Rs | HYPOTHESIS | order 9/20 (survey's "format bypass?" superseded) |
| `1b/06` | Master Link | HYPOTHESIS (strong) | order 10/20; survey "link" |
| `1b/14` | Select/Link/Bypass mode switch | HYPOTHESIS (strong) | order 11/20; survey "select" |
| `1b/39` | External Key | HYPOTHESIS (strong) | order 12/20; survey "external key" |
| `1b/3a` | Key Listen | HYPOTHESIS (strong) | order 13/20; survey "listen" |
| `1b/12` | Auto (automation enable) | HYPOTHESIS (strong) | order 14/20; survey "auto" |
| `1b/13` | Safe | HYPOTHESIS (strong) | order 15/20; survey "safe" |
| `1b/11` | Compare | HYPOTHESIS (strong) | order 16/20; survey "compare" |
| `1b/10` | Window | HYPOTHESIS (strong) | order 17/20; survey "window"; LED driven by CF Win `10/39` in S2 |
| `1b/02` | Cycle | CONFIRMED | test mode rgn 27 id 02; order 18/20 agrees |
| `1b/05` | Bypass | CONFIRMED | test mode rgn 27 id 05; order 19/20 agrees |
| `1b/1e` | Page | HYPOTHESIS (strong) | order 20/20; survey "page" |

Knob touches (`1f 25 27 26 22 2a`) = Knee/Hyst/Q, Attack/Q, Gain/Hold/In, Release/Freq, Ratio/Range/Freq, Threshold/Out:
CONFIRMED by the 13:13 survey. (Sweep order: top row L→R, then bottom row R→L.)

## EQ section (`a=1a`; manual p.68–73)

Layout: LF Notch/Shape switch (left), HF Notch/Shape switch (right); same plug-in block as Dynamics (no Ext Key/Key Lstn);
four band **In** switches under the Gain knobs; Cycle, Bypass, Page. Sweep 24 = 24.

| Address | Label | Status | Basis |
|---|---|---|---|
| `1a/25` | LF/HPF Shape (Notch/Shelf) | CONFIRMED | 13:09 survey; test mode rgn 26 id 37 |
| `1a/38` | HF/LPF Shape (Notch/Shelf) | CONFIRMED | 13:09 survey (HF bell→shelf) |
| `1a/04` | Lock | HYPOTHESIS (strong) | shared code = DYN `04`; EQ survey "lock" |
| `1a/08` | Save | HYPOTHESIS (strong) | = DYN; survey |
| `1a/07` | L | HYPOTHESIS (strong) | = DYN; survey |
| `1a/09` | C | HYPOTHESIS (strong) | = DYN; survey |
| `1a/0b` | R | HYPOTHESIS (strong) | = DYN; survey |
| `1a/03` | Save As | HYPOTHESIS (strong) | = DYN; survey |
| `1a/0c` | Ls | HYPOTHESIS (strong) | = DYN; survey |
| `1a/0d` | LFE | CONFIRMED | test mode rgn 26 id 13 |
| `1a/0e` | Rs | HYPOTHESIS | = DYN order (survey said "select") |
| `1a/06` | Master Link | HYPOTHESIS (strong) | = DYN; survey |
| `1a/14` | Select/Link/Bypass mode | HYPOTHESIS | = DYN order (EQ survey said "bypass", DYN survey "select") |
| `1a/12` | Auto | HYPOTHESIS (strong) | = DYN; survey |
| `1a/13` | Safe | HYPOTHESIS (strong) | = DYN; survey |
| `1a/11` | Compare | HYPOTHESIS (strong) | = DYN; survey |
| `1a/10` | Window | HYPOTHESIS (strong) | = DYN; survey; LED driven by `10/39` in S2 |
| `1a/2a` | LF In | CONFIRMED | survey + 15:33 survey |
| `1a/2e` | LMF In | CONFIRMED | survey |
| `1a/36` | HMF In | CONFIRMED | survey |
| `1a/3d` | HF In | CONFIRMED | survey |
| `1a/02` | Cycle | HYPOTHESIS (strong) | = DYN `02` (test mode); EQ survey "cycle" |
| `1a/05` | Bypass | CONFIRMED | survey 15:33–15:46 |
| `1a/43` | Page | HYPOTHESIS (strong) | order 24/24; EQ survey "page" |

## Miscellaneous controls (top right; manual p.7, p.50)

| Address | Label | Status | Basis |
|---|---|---|---|
| `20/04` | Timeline: Counter | HYPOTHESIS | order 1/3 |
| `20/03` | Timeline: Link | HYPOTHESIS | order 2/3 |
| `20/02` | Timeline: Edit/T-Line | HYPOTHESIS | order 3/3 |
| `10/0c` | Assign: Inputs | HYPOTHESIS | order 1/4 (narration only said "Outputs/Sends/Inserts") |
| `10/0d` | Assign: Outputs | HYPOTHESIS | order 2/4 |
| `10/0e` | Assign: Sends | HYPOTHESIS | order 3/4 |
| `10/0f` | Assign: Inserts | HYPOTHESIS | order 4/4 |
| `10/06` | Make Inactive: Inputs | HYPOTHESIS | order 1/4 |
| `10/07` | Make Inactive: Output | HYPOTHESIS | order 2/4 |
| `10/08` | Make Inactive: Sends | HYPOTHESIS | order 3/4 |
| `10/09` | Make Inactive: Inserts | HYPOTHESIS | order 4/4 |
| `10/0a` | Plug-in Auto Enable: Enab Para | HYPOTHESIS | order 1/2 |
| `10/0b` | Plug-in Auto Enable: Safe | HYPOTHESIS | order 2/2 |

The 2×2 Assign / Make Inactive grids could also be column-wise (Inputs, Sends, Outputs, Inserts); not distinguishable
from the sweep.

## Transport (`a=18`; manual p.75)

Layout: row 1 Master Record, AUDITION (Audition, Pre-Roll, Mark In, Mark Out, Post-Roll), TRANSPORT MODES (Pro Tools Online,
Machine, Transport =, Loop Playback, Track Punch, Quick Punch) = 12; row 2 locate (|◀ RTZ, ▶| End, Back, Back & Play,
Instant Playback) + Trim, Scrub, Shuttle; row 3 Rew, FF, Stop, Play, Record. **25 switches, 24 addresses swept**; row 1
is the short one (11 addresses `13 15 16 17 18 19 1a 1c 1d 1e 1f`, gaps at `14` and `1b`).

| Address | Label | Status | Basis |
|---|---|---|---|
| `18/13` | Master Record | HYPOTHESIS | row 1 order 1/11 |
| `18/15` | Audition | CONFIRMED | test mode rgn 24 id 21 |
| `18/16` | Pre-Roll | HYPOTHESIS | order 3/11 |
| `18/17` | Mark In | HYPOTHESIS | order 4/11 |
| `18/18` | Mark Out | HYPOTHESIS | order 5/11 |
| `18/19` | Post-Roll | HYPOTHESIS | order 6/11 |
| `18/1a` | Pro Tools Online | CONFIRMED | test mode rgn 24 id 26 |
| `18/1b` | Machine or Transport = | HYPOTHESIS (strong) | not swept; addresses run in panel order between the `1a` and `1d` anchors |
| `18/1c` | Transport = or Machine | HYPOTHESIS (strong) | between the `1a` and `1d` anchors |
| `18/1d` | Loop Playback | CONFIRMED | test mode rgn 24 id 29 |
| `18/1e` | Track Punch | HYPOTHESIS (strong) | between the `1d` and `1f` anchors |
| `18/1f` | Quick Punch | CONFIRMED | test mode rgn 24 id 31 |
| `18/0e` | RTZ (|◀) | CONFIRMED | survey ("all the way left") |
| `18/0f` | End (▶|) | CONFIRMED | survey ("all the way right") |
| `18/10` | Back | HYPOTHESIS (strong) | order 3/5; PT drove `18/10` LED as Back |
| `18/11` | Back & Play | CONFIRMED | test mode rgn 24 id 17 |
| `18/12` | Instant Playback | HYPOTHESIS | order 5/5 |
| `18/08` | Trim | HYPOTHESIS | order 1/3 |
| `18/01` | Scrub | HYPOTHESIS | order 2/3 |
| `18/02` | Shuttle | HYPOTHESIS | order 3/3 |
| `18/03` | Rewind | CONFIRMED | survey 15:33 |
| `18/04` | Fast Forward | CONFIRMED | survey |
| `18/05` | Stop | CONFIRMED | survey |
| `18/06` | Play | CONFIRMED | test mode rgn 24 id 06 |
| `18/07` | Record | CONFIRMED | survey |
| `18/00` | Scrub/Shuttle wheel (encoder, not a switch) | HYPOTHESIS (strong) | encoder deltas on `18/00` in sweep |

## Session management (`a=1e`; manual p.84)

Layout: Go To, Clear Clip, All Notes Off, Publish, Save, Redo, Undo. Sweep `02 01 03 04 05 06 07`: 7 = 7. The narration
"Save, Redo, Undo" was spoken over the next group (`1d`), but only `1e` has room for them.

| Address | Label | Status | Basis |
|---|---|---|---|
| `1e/02` | Go To | HYPOTHESIS | order 1/7 |
| `1e/01` | Clear Clip | HYPOTHESIS (strong) | order 2/7; PT drove the Clear Clip LED at `1e/01` |
| `1e/03` | All Notes Off | HYPOTHESIS | order 3/7 |
| `1e/04` | Publish | HYPOTHESIS | order 4/7 |
| `1e/05` | Save | HYPOTHESIS | order 5/7 |
| `1e/06` | Redo | HYPOTHESIS | order 6/7 |
| `1e/07` | Undo | HYPOTHESIS | order 7/7 |

## Window management (`a=1d`; manual p.83)

Layout 3×3: Workspace, MIDI Event List, Mic Pre / Mem Loc, Transport, Pan / Mix, Edit, Plug-In. Sweep `03`–`0b`: 9 = 9.
**Resolved:** test mode shows Mix = `1d/09`, so reading order was right and the PT-session LED note had them swapped.

| Address | Label | Status | Basis |
|---|---|---|---|
| `1d/03` | Workspace | HYPOTHESIS | order 1/9 |
| `1d/04` | MIDI Event List | HYPOTHESIS | order 2/9 |
| `1d/05` | Mic Pre | HYPOTHESIS | order 3/9 |
| `1d/06` | Mem Loc | HYPOTHESIS | order 4/9 |
| `1d/07` | Transport | HYPOTHESIS | order 5/9 |
| `1d/08` | Pan | HYPOTHESIS | order 6/9 |
| `1d/09` | Mix | CONFIRMED | test mode rgn 29 id 09 (reading order was right) |
| `1d/0a` | Edit | HYPOTHESIS (strong) | exclusive partner of Mix `1d/09` |
| `1d/0b` | Plug-In | HYPOTHESIS (strong) | order 9/9; S2: CF Win `10/39` drove this LED |

## Nudge / Bank (`a=13`; manual p.80)

| Address | Label | Status | Basis |
|---|---|---|---|
| `13/00` | Nudge ◀ | CONFIRMED | survey 13:49:45 (`bridge/constants.py`) |
| `13/01` | Nudge ▶ | CONFIRMED | survey 13:49:45 |
| `13/04` | Bank ◀ | CONFIRMED | survey 13:49:45 |
| `13/05` | Bank ▶ | CONFIRMED | survey 13:49:45 |

## Zoom / Navigate (`a=19`; manual p.80)

Layout: Zoom, Navigate (top corners), ▲, ◀ Prev, Next ▶, ▼, Zoom Presets 1–5. Sweep `00`–`0a`: 11 = 11. Order taken from
the narration ("Zoom/Navigate, arrows, Zoom 1–5"); the arrow order is reading order.

| Address | Label | Status | Basis |
|---|---|---|---|
| `19/00` | Zoom | HYPOTHESIS | order 1/11 |
| `19/01` | Navigate | HYPOTHESIS | order 2/11 |
| `19/02` | ▲ Up | HYPOTHESIS | order 3/11 |
| `19/03` | ◀ Prev | HYPOTHESIS | order 4/11 |
| `19/04` | Next ▶ | HYPOTHESIS | order 5/11 |
| `19/05` | ▼ Down | HYPOTHESIS | order 6/11 |
| `19/06`–`19/0a` | Zoom Presets 1–5 | HYPOTHESIS | order 7–11/11 |

## Soft Keys (`a=1f`; manual p.85)

Layout: 6 Func soft keys in a 3×2 grid (1 2 / 3 4 / 5 6), then four rows of six: MANAGEMENT Snapshot, Group, Track,
Playlist, Window + Audio Files; EDIT Func 1, Func 2, Func 3, Modes, Tools + Show/Hide; MEM/MIDI Mem Loc, MIDI, User,
CONSOLE PREFS Operation, Meter + TRK SIZE Up; AUTOMATION Auto Match, Join, Actions, Modes, Utility + TRK SIZE Down.
30 switches; sweep has 30 entries but `1f/16` twice → 29 distinct addresses.

| Address | Label | Status | Basis |
|---|---|---|---|
| `1f/18` | Soft key 1 | HYPOTHESIS | order 1/6 |
| `1f/1a` | Soft key 3 (column-wise) / 2 (row-wise) | HYPOTHESIS | order 2/6 |
| `1f/1c` | Soft key 5 (column-wise) / 3 (row-wise) | HYPOTHESIS | order 3/6 |
| `1f/19` | Soft key 2 (column-wise) / 4 (row-wise) | HYPOTHESIS | order 4/6 |
| `1f/1b` | Soft key 4 (column-wise) / 5 (row-wise) | HYPOTHESIS | order 5/6 |
| `1f/1d` | Soft key 6 | HYPOTHESIS | order 6/6 |
| `1f/00`–`1f/04` | Management: Snapshot, Group, Track, Playlist, Window | HYPOTHESIS | row order 1–5 |
| `1f/14` | Audio Files | HYPOTHESIS | row order 6 |
| `1f/05`–`1f/09` | Edit: Func 1, Func 2, Func 3, Modes, Tools | HYPOTHESIS | row order 1–5 |
| `1f/15` | Show/Hide | HYPOTHESIS | row order 6 |
| `1f/0a` | Mem Loc | HYPOTHESIS | row order 1 |
| `1f/0c` | MIDI | HYPOTHESIS | row order 2 |
| `1f/0e` | User | HYPOTHESIS | row order 3 |
| `1f/10` | Operation | HYPOTHESIS | row order 4 |
| `1f/12` | Meter | HYPOTHESIS | row order 5 |
| `1f/16` | Trk Size Up | HYPOTHESIS | row order 6 (also logged as 5th of the next row) |
| `1f/0b` | Auto Match | HYPOTHESIS | row order 1 |
| `1f/0d` | Join | HYPOTHESIS | row order 2 |
| `1f/0f` | Actions | HYPOTHESIS | row order 3 |
| `1f/11` | Automation Modes | HYPOTHESIS | row order 4 |
| (`1f/13`?) | Utility | HYPOTHESIS | sweep logged `16` here; the `0a/0b … 12/13` pattern predicts `13` |
| `1f/17` | Trk Size Down | HYPOTHESIS | row order 6 |

The Func grid order `18 1a 1c 19 1b 1d` is regular (row pairs `18/19`, `1a/1b`, `1c/1d`) if the user pressed down the
left column first — the same column-wise habit seen in Auto Enable. Row-wise reading gives the alternative labels shown.

## Modifiers (`a=21`; manual p.42)

| Address | Label | Status | Basis |
|---|---|---|---|
| `21/00` | Shift | HYPOTHESIS | order 1/4, narration "Shift" |
| `21/01` | Ctrl | HYPOTHESIS | order 2/4 |
| `21/02` | Option (Mac) / Start-Win | HYPOTHESIS | order 3/4 |
| `21/03` | ⌘ Command (Mac) / Alt | HYPOTHESIS | order 4/4 |

## Not swept

Monitor section (Inputs, Cues, Listen/Talkback, speaker select, Dim, Mute, Mono, …) and the Global Talkback switch have
no sweep entries. Whether they live on `a=1c`/another region or were skipped is unknown.

## Doubts (verify in switch test mode: press, read `rgn`/`id` = `a`/`b` in decimal)

1. **Global upper panel: 17 switches, 16 addresses.** One Auto Write To switch has no address; `10/1d` is the gap.
   Press Start, All, Current, End, AllEnab and both Flips (expect rgn 16, ids 26–30 and 4/5). Also check whether the
   console's Write To labels are Start/All/Current/End/AllEnab (panel art) or All/Start/End/Punch/Next (manual text).
2. **Auto Enable press order** (`13 14 16 18 15 17 19`) is mapped column-wise. Press Vol and Snd Vol: expect id 20 / 21.
3. **Narration vs. panel in the global upper panel:** "Page down/up, Inserts, Pan, Bypass, Spill" and "Focus channel"
   do not match any printed labels there; confirm `10/04`, `10/05` are the Flips (id 4, 5) and `10/10` is SW Mode (id 16).
4. **Window management Mix/Edit:** reading order says Mix `1d/09`, Edit `1d/0a`; the PT-session LED note says the
   reverse. Press Mix (expect rgn 29 id 9 by order).
5. **Transport row 1: 12 switches, 11 addresses** (gaps `18/14`, `18/1b`). Which switch is missing shifts every label
   after it. Press Audition (id 21?), Pro Tools Online (id 26?), Machine (id 28?), Loop Playback (id 30?),
   Quick Punch (id 20 or 27?). `18/1d` (pressed unnamed at 15:33:43) is Transport = by order.
6. **EQ shape switches:** sweep pressed `38` before `25`, opposite to reading order (LF is left). The 13:09 survey
   behaviour (LF bell→shelf→HPF on `25`) makes `25` = LF; a test-mode press of the LF Shape switch (expect id 37)
   settles it.
7. **Plug-in `0d`/`0e`/`14`:** earlier surveys called these "LCRS"/"surround format", "select"/"format bypass", and
   "bypass"/"select". Layout says LFE, Rs, Select/Link/Bypass mode. Press LFE (expect rgn 27 id 13), Rs (id 14),
   mode switch (id 20).
8. **Soft keys:** `1f/16` logged twice; Utility presumed `1f/13`. Press Utility (expect rgn 31 id 19) and
   Trk Size Up (id 22). Func keys 2–5 depend on row- vs column-wise pressing: press Func 2 (id 25 row-major-pairs, 26 otherwise).
9. **Custom Faders / Assign / Make Inactive 2-column grids:** row- vs column-wise is undetermined; press CF Map
   (expect id 53 row-wise, 55 column-wise) and Assign Outputs (id 13 row-wise, 14 column-wise).
10. **Zoom/Navigate arrows:** order of `19/02`–`05` assumed Up, Prev, Next, Down; press ▼ (expect rgn 25 id 5).
11. **Channel-strip mode block** has no anchor at all; one press of Pg Dn (expect id 33) and Sends (id 34) would fix
    the pair orientation for all strips.

## Test-mode readings, 2026-11-16 ~16:35 (resolved doubts)

Mix `1d/09`; Audition `18/15`; PT Online `18/1a`; Loop Playback `18/1d`; Quick Punch `18/1f`; strip Pg Dn `21`;
Auto Enable Vol `10/14` and Snd Vol `10/15` (column-wise pressing confirmed); LF Shape `1a/25`; EQ LFE `1a/0d`.
Transport row 1 fits panel order once these anchors are applied, and the unswept address is `18/1b`. Still open: the
plug-in Sel/Link/Bypass mode switch: `1a/14` CONFIRMED (test mode rgn 26 id 20).

## LED = switch address, webcam check 2026-11-16 ~16:38

The main unit was claimed with all LEDs off, then each panel's swept switch addresses were lit as one group (one-off probe,
photos in `docs/img/led_groups_*.jpg`). In every panel in camera view, the LEDs at those addresses lit on that panel:
global upper, global lower (Custom Faders + Auto Mode, red mode LEDs), Assign, DYN and EQ switch grids (plus the yellow In
LEDs), transport/Audition (red Master Record) and soft keys. **CONFIRMED for those panels: a switch's LED is at the switch's
address.** Out of view, so inconclusive: main-unit strip mode buttons (top edge), Management/Window, Timeline/Zoom/Modifiers.
The monitor-section ring LEDs stay lit throughout (XMON-driven, not the host).
