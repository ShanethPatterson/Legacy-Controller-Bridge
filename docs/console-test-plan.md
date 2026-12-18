# Console test plan (next session with the console)

Built and tested offline or live against EuControl, not yet confirmed on the console. Last console session:
2026-12-01 (Option + touch verified; Do To All modes and folder spill fixed after it, re-check below). EuControl pointed
at "Avid Control-4401" (iPad app closed).

```sh
cd swift && swift build
.build/debug/dcommand --mapping ../docs/examples/test-profile.json --dump ../captures/run/dump70.bin
# or the app (same engine): swift run DCommandApp
```

## 1. Swift engine = Python bridge (first, ~5 min)
- [ ] Bridge Ready → EuCon Connct → track names; meters (stereo L/R, mono level + GR); clip
- [ ] Faders both ways; touch shows dB; **after releasing a fader, no twitch** (1 s repaint)
- [ ] Mute / Solo / Select / Rec / Input + LEDs; solo-implied mute blink; Solo Clear; Do To All / Selected tap, hold, double-press latch (fixed after 12-01)
- [ ] EQ / DYN knobs, In, Bypass, plug-in names; transport play/stop/rew/ff/loop; counter
- [ ] Insert, move, delete a track; make one inactive; close/open a folder → strips follow, no stale LEDs

## 2. New behaviour
- [ ] **Stereo right pan** on the lower knob (param 47 + touch 49)
- [ ] **Sends on faders**: double-press a strip's **Sends** (address 22 is a guess; if nothing happens, find it in
      switch test mode and tell me). Expect sends a–h on the 8 main-unit faders, names on the displays, Custom
      Fader LEDs lit; move a fader and compare Pro Tools' send level (the curve between −∞ and 0 dB is a guess).
      Double-press Sends again to return
- [ ] **Folder spill**: double-press Select on a folder track → folder + members at the right end; again to return.
      Single Select must still feel instant; only the folder's own members spill (fixed after 12-01)
- [ ] **Bank right-justify**: a session with < 24 tracks ends on strip 24
- [ ] **Save soft key**: Session **Save** (1e/05) lights while unsaved (if EuControl's Save key is on the bridge's page)
- [ ] **Layouts**: hold Custom Faders "Tracks" (10/36) to store the current bank as layout 1; bank away; tap it to
      recall (its LED lights); tap again to return. Same with 10/37 for layout 2
- [ ] **Soft-key page**: Func 6 (1f/1d) selects EuControl grid page 1 (HYPOTHESIS). Watch the log for soft key labels
      arriving; then try a soft key on that page

## 2b. Built 2026-11-18 (verified live against EuControl, not on the console)
- [ ] **EQ / DYN Page** (1a/43, 1b/1e guessed): steps the plug-in's pages, display "Pg 2/3"; Page LED lit when > 1 page
- [ ] **Q on every EQ band** via the knob's Select; a knob whose parameter is on another page jumps there on touch
- [ ] **Cycle** (1a/02, 1b/02): EuControl's EQ / Dyn plug-in, then each mapped insert (e.g. IVORY5), knobs follow
- [ ] **Unmapped knob** (e.g. LF Q with IVORY5 only) reaches the insert through the Inserts page
- [ ] **Shift + Select** extends, **Cmd + Select** adds (modifier switches 21/00, 21/03)
- [ ] Bind `channel.inserts` to a spare switch in the app: main-unit upper encoders show the inserts; Sel opens one,
      B/M/P bypasses, `channel.back` returns; pressing the switch again = pan back
- [ ] Bind `layout.menu`: Func soft keys show layout names, recall them, the menu switch pages by six
- [ ] Soft key display bottom row names the Func keys' EuControl keys (1f/24-29)
- [ ] Preferences: "Bank to the focused track", "Last strip shows the focused track"

## 2c. Built 2026-12-01 and 2026-12-15
- [ ] **Record** (18/07) arms; its LED flashes with Pro Tools' armed state. **RTZ** (18/0e) goes to start
- [ ] **Set to Default** (10/21 guessed) + Select: that track to 0 dB; tap / hold / latch; with Do To All, every track
- [ ] **Esc** (10/2c guessed) cancels a Pro Tools dialog (EuControl's "Cancel" key must be on the shown page)
- [ ] **Master fader meter** moves (from the level stream); **GR**: 10 dB of reduction reaches the −10 mark

## 3. App
- [ ] The on-screen console matches the hardware (names, LEDs, faders, meters); **Simulate** presses switches
- [ ] `swift run DCommandApp`: hover a control → its action; change a strip switch in the inspector → the console
      follows at once; Fader layouts page shows the session's tracks; Soft keys → Auto-match

Note anything wrong with the time (hh:mm:ss); the `--dump` file lets me replay it.
