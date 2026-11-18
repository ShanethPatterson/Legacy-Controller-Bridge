# Switch mapping file (user-assignable main-unit switches)

The bridge maps main-unit switch addresses to named actions. The defaults reproduce the console's printed layout. A JSON
file passed with `--mapping` overrides individual switches. This is the layer a GUI editor (planned SwiftUI app) will
write.

```sh
.venv/bin/python -m bridge.mapping > my-mapping.json     # start from the defaults
.venv/bin/python -m bridge --mapping my-mapping.json
```

```json
{"main_unit": {"18/06": "transport.play", "1f/00": "transport.stop", "10/2e": "none"}}
```

- **Gestures:** a value may be an object instead of an action: `{"press": "transport.play", "double":
  "transport.stop", "hold": "transport.loop"}`. Switches without `double` or `hold` act on the press itself; with
  `double` the single press waits `DOUBLE_PRESS_S` (0.3 s) for a second one, unless `"instant": true`: then the single
  fires at once and a quick second press runs the double instead; `hold` fires after `HOLD_S` (0.6 s).
- **Keys** are switch addresses `"a/b"` in hex. The console's switch test mode shows the same address as `rgn`/`id` in
  decimal, and `docs/dcommand-switch-map.md` lists every surveyed switch with its printed label.
- **Values** are action names. `"none"` unassigns a default. An unknown action or a malformed address stops the bridge
  with an error naming the entry.

| Action | Behaviour |
|--------|-----------|
| `transport.play`, `transport.stop`, `transport.loop` | EUCON transport command on press (loop = the iPad's loop button; playback vs record unconfirmed) |
| `transport.rewind`, `transport.ff` | runs while held |
| `automation.write/touch/latch/read/off` | set that mode on the selected tracks (all while Do to All or Option is held) |
| `automation.trim` | toggle Trim on the same tracks |
| `solo_clear` | unsolo every soloed track |
| `do_to_all`, `do_to_selected` | held: the next strip Mute/Solo/Rec/Input or automation action applies to all / selected tracks |
| `modifier.shift/ctrl/option/cmd` | held modifiers: Option = all, Option+Shift = selected, Option + fader touch = 0 dB, Shift + strip auto = backward |
| `bank.left/right`, `nudge.left/right` | move the strip→track map by 24 / 1 |
| `softkey:<label>` | press/release the EuControl soft key currently showing that label (case and spacing ignored), on the 12-key set or the grid page shown; the switch's LED follows that key's light (e.g. `"1e/05": "softkey:Save"` lights while the session is unsaved). Keys on other grid pages are not reachable yet |
| `softkey.<bank>.<key>` (hex) | press/release EuControl soft key `key` of `bank`: bank `02` = your command soft keys (Save = `01`, Loop Play `0e`, Loop Record `0f`), bank `03` = Memory Locations (`00` = 1). Key = position on EuControl's soft key page, so what it does is whatever you assigned in EuControl |

Default soft keys: the 24 category keys `1f/00`–`1f/17` fire bank `02` keys `00`–`17` in address order (their printed
labels do not match your EuControl assignments). The six Func keys `1f/18`–`1f/1d` fire Memory Locations 1–6
(bank `03` keys `00`–`05`). Soft key LEDs and labels are not mirrored yet; EuControl sends labels as
`80 [bank] [key] [field] …` strings and state as `00 [bank] [key] [sub] …` records, decoded in `docs/protocol-eucon.md`.

## Strip template

`"strip"` maps the strip switches, identical on every strip of every unit, by switch byte in hex
(`docs/dcommand-switch-map.md`, channel strip). Defaults:

```json
{"strip": {"45": "track.mute", "44": "track.solo", "43": "track.select", "42": "track.rec", "4e": "track.input",
           "46": "track.automation", "4c": "track.trim"}}
```

`track.folder_spill` (default: instant double press of Select) shows a folder and its members side by side at the
`sends_align` end (opening the folder first if needed), again from any strip to return; `track.folder_open` toggles
the folder. `track.sends_on_faders` (default: instant double press of Sends, `22`, address unconfirmed) puts that track's sends a–h on the
8 faders at the `sends_align` end; the same action from any strip returns to tracks. Track actions act on that strip's track (Do to All / Option ganging included); a switch's LED shows the state its
action toggles, so remapping moves the light with it. Any main-unit action also works on a strip switch, and strip
switches take the same `{"press", "double", "hold"}` gestures.

## Preferences

The same file takes a `"prefs"` section (`python -m bridge.mapping` writes the defaults). Unknown names or values stop
the bridge with an error.

```json
{"prefs": {"bank_align": "right", "units": ["D-CMD-F", "D-CMD-M"]}, "main_unit": {}}
```

| Preference | Values | Behaviour |
|------------|--------|-----------|
| `sends_align` | `right` (default), `left` | Which end of the surface shows sends on faders (and folder spills) |
| `meter_mono` | `level_gr` (default), `level`, `gr` | Mono strip meter columns: level + gain reduction, level on both, or GR on both |
| `meter_stereo` | `lr` (default), `lr_gr`, `sum_gr` | Stereo: L/R, L/R with GR overlaid on both columns, or the louder side + GR |
| `meter_range` | `full` (default), `compact` | `compact`: level uses only the green segments (clip still lights), GR only the yellow |
| `bank_align` | `left` (default), `right` | `right`: a session with fewer tracks than the 24 strips ends on strip 24, so the tracks sit next to the main unit and the left-hand strips stay empty. A bigger session banks as usual; set once track data arrives on each connection |
| `units` | list, default `["D-CMD-F", "D-CMD-M"]` | The console units, left to right: any mix of `D-CMD-F` (16-strip fader module) and `D-CMD-M` (main unit, 8 strips); strips are numbered across them in this order. Without a main unit its controls are simply absent |

Limits today: only main-unit switches are mappable (strip switches, EQ/DYN sections and encoders are fixed). LED
feedback for automation modes, Solo Clear and transport follows their default addresses, except transport LEDs, which
follow the mapping.
