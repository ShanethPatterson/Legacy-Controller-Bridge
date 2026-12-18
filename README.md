# dcommand-bridge

Lets a Digidesign D-Command drive Pro Tools on Apple Silicon by emulating an Avid Control EUCON surface (the iPad
app's device type: plug-in, EQ/Dyn, sends, metering and soft keys, no challenge/response). Clean-room and wire-level
only, from captures of owned hardware: no Avid binaries are disassembled, decompiled or patched, and no SDK is used.

## Requirements

- macOS 14+, the console on `en11` (`interfaceName` in `swift/Sources/DCommandKit/Constants.swift`).
- Your user in the `access_bpf` group (raw Ethernet without sudo).
- Pro Tools in **EUCON** mode (Peripherals): it talks to EUCON or the D-Command, not both. Pro Tools frontmost.
- EuControl pointed at **"Avid Control-4401"** (one-time "Add"). One Avid Control at a time: close the iPad app.

## App and CLI (`swift/`)

```sh
cd swift
swift test                                   # offline; capture replays skip when captures/ is absent
swift run DCommandApp                        # the app; profile in ~/Library/Application Support/DCommand/profile.json
swift run DCommandApp --snapshot /tmp/c.png  # render the console page offscreen
swift run dcommand --mapping PROFILE.json [--dump ../captures/run/dumpN.bin]   # headless; --dump records EuControl
DCOMMAND_LIVE=1 swift test --filter Live     # against live EuControl + Pro Tools (throwaway session)
```

Console status on the strip name cells:

| Message | Meaning |
|---|---|
| `Bridge Ready / Waitng for EuCon` | Console claimed, EuControl not connected (check its surface list) |
| `EuCon Connct` + Custom Fader lights | Connected, no track data: bring Pro Tools to the front with a session open |

It recovers on its own from Pro Tools restarts, EuControl reconnects and the console's Ethernet adapter dropping.

## Protocol lab (Python)

The Python bridge is the reference the Swift engine was ported from (`ParityWithPython` replays a session through
both) and the fastest place to decode new messages. New features land in Swift only.

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python -m unittest discover -s tests -t .
.venv/bin/python -m bridge [--dump captures/run/dumpN.bin]
.venv/bin/python -m bridge.dcmd.echo --seconds 60        # claim the units; controls echo back
.venv/bin/python -m tools.sync_check captures/run/dumpN.bin   # event-built state == full repaint
```

Capturing one action (the Pro Tools Mac sees all console traffic; no SPAN needed):

```sh
tcpdump -i en11 -U -w captures/live.pcap 'ether proto 0x885f or (vlan and ether proto 0x885f)'   # leave running
.venv/bin/python analysis/cut.py --discard           # drop what came before
.venv/bin/python analysis/cut.py strip1_mute_press   # after the action -> captures/dcmd__strip1_mute_press.pcap
.venv/bin/python analysis/diff.py IDLE ACTION        # packets unique to an action
```

Wireshark dissectors: copy `dissectors/*.lua` to your personal Lua plugins folder (About → Folders).

## Docs

- `protocol-dcommand.md`, `protocol-eucon.md`: field tables, each tagged CONFIRMED (with source) or HYPOTHESIS.
- `switch-audit.md`: every console switch vs the Swift engine (bound, doable, blocked).
- `feature-matrix.md`: bridge status per feature vs the D-Command and EUCON surfaces, and what to build next.
- `feature-checklist.md`: every manual feature, by priority.
- `dcommand-switch-map.md`: switch address → printed label. `dcommand-manual-notes.md`: the Guide, summarized.
- `capture-requests.md`, `console-test-plan.md`: what the next console session should capture and check.
- `gui-app-plan.md`: the app's design principles. `mapping.md`: the profile's switch bindings.

Captures and the D-Command Guide PDF are not in the repo.

## License

GPL-3.0. Not affiliated with or endorsed by Avid Technology. Avid, Pro Tools, EUCON, EuControl, D-Command and ICON
are trademarks of their respective owners, used only to describe compatibility.
