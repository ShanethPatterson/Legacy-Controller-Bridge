# D-Command Guide: notes relevant to the bridge

Source: `docs/D-Command_Guide.pdf` (user-provided). Printed page numbers (PDF page = printed + 6).
These are the manual's statements, not wire observations. Wire facts stay in protocol-dcommand.md.

## Confirms wire findings
- Encoder LED rings: **15 LEDs** (p. 36). Matches bits 17–31.
- Channel meters: **dual 32-segment** bar graphs, top LED red = clip (p. 30). Matches the 32-bit columns, bit 31 = Clip.
- Mute LED **flashes when implicitly muted by another track's solo** (p. 40). The bridge blinks in software.
- EQ / Dynamics section display: plug-in **name by default, parameter value while an encoder is touched** (pp. 64, 71).
- Display sleep: Utility > Prefs > Sleep, 1–59 min, 1–12 h, or Off (p. 139).

## EQ section (pp. 68–73)
- Four columns (LF/HPF, LMF/MF, HMF/Level, HF/LPF). Each has Q (top), Frequency (middle), Gain (bottom) and a **Filter In** switch.
- Indicators: LF/HPF, LMF/MF, HMF/Level, HF/LPF; Notch/Shelf indicators beside the LF and HF Notch/Shape switches.
- HMF top/middle double as Input/Output level on some plug-ins (p. 70).
- Page switch selects which bands the columns control on multi-band plug-ins.
- Output meter + Clip indicator (cleared by Clear Clip) (p. 73).

## Dynamics section (pp. 61–67)
- Knobs: Knee/Hysteresis/Q, Ratio/Range/Frequency, Attack/Q, Release/Frequency, Gain/Hold/Input, Threshold/Output.
  Indicators next to each show the active function (p. 66).
- External Key (key input on/off, lit when on), Key Listen (lit when on) (p. 66).
- Meters: **Output** (+ Clip) and **Gain Reduction** (compressor/limiter scale left, expander/gate scale right) (p. 67).

## Shared plug-in switches (both sections)
Cycle (next plug-in, "No Insert" included), Bypass, Page (lit only for multi-page plug-ins), Window (open/close plug-in window),
Compare, Auto (automation enable mode), Safe, Lock (keep plug-in when focus changes, lit while locked), Save / Save As
(flash while the dialog is open), Master Link (multi-mono), Channel Select L C R Ls Rs LFE, Select/Link/Bypass mode.

## Per-encoder and strip indicators
- Encoder Auto LED: green = Read, yellow = armed in a write mode, red = writing (p. 36). Encoder clip LED red, flip LED yellow.
- Record enable flashes while armed and stopped; solid while recording (p. 39).
- Automation mode LEDs: WR/TC/LT red, TM yellow, RD green; Write flashes; Touch/Latch flash while writing (p. 41).
- Channel display modes: Track Name, Group/Name, Track #/Name, Headroom, Level (p. 47). Fader touch shows the volume in dB.
- Two 6-character encoder displays per strip (name, value while touched).

## Gain reduction on channel meters
GrChan preference: channel meters show the dynamics gain reduction when the plug-in is focused on a strip (p. 89).
Gain reduction is drawn **top to bottom** (p. 130). This matches the planned second-column GR display.

## Focus
With Select/Focus = Focus, Select brings the channel into the Dynamics/EQ sections (exclusive) (p. 40). The first dynamics/EQ
plug-in is focused automatically; Cycle steps to others (p. 56). FCStrp duplicates the focused channel beside Global Controls (p. 110).
