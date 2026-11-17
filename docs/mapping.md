# Switch mapping file (user-assignable main-unit switches)

The bridge maps main-unit switch addresses to named actions. The defaults reproduce the console's printed layout. A JSON
file passed with `--mapping` overrides individual switches. This is the layer a GUI editor (planned SwiftUI app) will
write.

```sh
.venv/bin/python -m bridge.mapping > my-mapping.json     # start from the defaults
.venv/bin/python -m bridge --capture … --mapping my-mapping.json
```

```json
{"main_unit": {"18/06": "transport.play", "1f/00": "transport.stop", "10/2e": "none"}}
```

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

Limits today: only main-unit switches are mappable (strip switches, EQ/DYN sections and encoders are fixed). LED
feedback for automation modes, Solo Clear and transport follows their default addresses, except transport LEDs, which
follow the mapping.
