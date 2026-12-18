# Profile file (switch bindings and preferences)

The engine binds every console switch to a named action; the defaults reproduce the D-Command's printed layout. A
profile overrides individual entries. The app keeps it at `~/Library/Application Support/DCommand/profile.json` and
saves only what differs from the defaults; `dcommand --mapping FILE` (and the Python bridge) read the same format.

```json
{"main_unit": {"18/06": "transport.play", "1f/00": "transport.stop", "10/2e": "none"},
 "strip": {"45": "track.mute"},
 "prefs": {"bank_align": "right", "units": ["D-CMD-F", "D-CMD-M"]}}
```

- **Keys:** main-unit switches are `"a/b"` in hex; strip switches are the switch byte in hex, the same on every strip.
  The console's switch test mode shows the address as `rgn`/`id` in decimal; `docs/dcommand-switch-map.md` lists every
  surveyed switch with its printed label.
- **Values:** an action name, or `"none"` to unassign a default. An unknown action, malformed address or bad preference
  stops the engine with an error naming the entry.
- **Gestures:** a value may be `{"press": …, "double": …, "hold": …}`. With `double`, the single press waits
  `doublePressS` (0.3 s) for a second one, unless `"instant": true`: the single fires at once and a quick second
  press runs the double. `hold` fires after `holdS` (0.6 s).
- A switch's LED shows the state its action toggles, so remapping moves the light with it.

## Actions

| Action | Behaviour |
|--------|-----------|
| `transport.play/stop/loop/record/rtz` | EUCON transport command on press; Record's LED follows Pro Tools' armed state |
| `transport.rewind`, `transport.ff` | run while held |
| `automation.write/touch/latch/read/off`, `automation.trim` | mode / Trim on the selected tracks (all while Do To All or Option is held) |
| `solo_clear` | unsolo every soloed track |
| `do_to_all`, `do_to_selected`, `set_to_default` | tap = next operation, hold = while held, double press = latched (Guide pp. 46–47); Set to Default + Select = 0 dB |
| `modifier.shift/ctrl/option/cmd` | held modifiers: Option = all, Option+Shift = selected, Option + fader touch = 0 dB, Shift + strip auto = backward, Shift/Cmd + Select = range/add |
| `bank.left/right`, `nudge.left/right` | move the strip→track map by a surface / one strip |
| `track.mute/solo/select/rec/input/automation/trim` | on that strip's track (Do To All / Option ganging included) |
| `track.folder_spill`, `track.group_spill` | the folder and its members, or the tracks sharing the group, at the `sends_align` end; again to return |
| `track.folder_open`, `track.sends_on_faders` | toggle the folder; that track's sends a–h on the faders (again to return) |
| `layout.N`, `layout.store.N`, `layout.menu` | recall/toggle custom fader layout N, store the current strips as N, layouts on the soft keys |
| `channel.<page>`, `channel.back`, `channel.config` | EuControl knob page (`inserts input dynamics eq sends pan group mix`) on the main unit's upper encoders; out of a plug-in; assign mode |
| `softkey:<label>` | the EuControl soft key currently showing that label (case and spacing ignored); the LED follows its light |
| `softkey.<bank>.<key>` (hex), `softkey.page.N` | a soft key by position (bank `02` command keys, `03` Memory Locations); show grid page N (HYPOTHESIS) |

Defaults beyond the printed layout: the 24 soft keys fire bank `02` keys in address order, the six Func keys Memory
Locations 1–6, Esc = `softkey:Cancel`, Save = `softkey:Save`; double press of Select = folder spill, of Sends = sends
on faders.

## Other sections

- `layouts`: custom fader layouts (tracks by name, blanks, pages, or every track of a colour or type); edited in the
  app's Fader layouts page.
- `plugin_maps`: per plug-in, which parameter each EQ / Dynamics knob drives; edited in the app's Plug-in maps page.

## Preferences

| Preference | Values | Behaviour |
|------------|--------|-----------|
| `units` | list, default `["D-CMD-F", "D-CMD-M"]` | console units left to right, any mix; strips numbered across them |
| `bank_align` | `left` (default), `right` | `right`: a short session ends on the last strip, next to the main unit |
| `sends_align` | `right` (default), `left` | which end shows sends on faders and spills |
| `follow_focus` | `off` (default), `on` | bank to the focused track when it is off the surface |
| `focus_strip` | `off` (default), `on` | the last strip always shows the focused track; banking skips it |
| `meter_mono` | `level_gr` (default), `level`, `gr` | mono columns: level + gain reduction, level on both, or GR on both |
| `meter_stereo` | `lr` (default), `lr_gr`, `sum_gr` | L/R, L/R with GR overlaid, or the louder side + GR |
| `meter_range` | `full` (default), `compact` | `compact`: level in the green segments (clip still lights), GR in the yellow |
