# dcommand-bridge

A native Apple Silicon bridge that lets a Digidesign D-Command drive Pro Tools by emulating
an Avid Control EUCON surface. All protocol work is clean-room and wire-level only, built from
captures of owned hardware. No Avid binaries are disassembled, decompiled, or patched.

## Setup

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
```

## Running the bridge

Prerequisites:
- macOS on the Pro Tools Mac, with the console on `en11` (`INTERFACE` in `bridge/constants.py`).
- Your user in the `access_bpf` group (raw Ethernet without sudo).
- Pro Tools in **EUCON** mode (Peripherals), not D-Command/HUI. PT talks to EUCON or the D-Command, not both.
- EuControl pointed at **"Avid Control-4401"** (the bridge's surface; one-time "Add" in EuControl).
- Only **one Avid Control at a time**: close the iPad Avid Control app first.
- Pro Tools must be **frontmost** for EuControl to send track data.

```sh
.venv/bin/python -m bridge [--dump captures/run/dumpN.bin]   # --dump: append every byte EuControl sends, for analysis
pkill -TERM -f "\-m bridge"    # stop it (SIGTERM shuts down cleanly)
```

The bridge builds its own EUCON handshake (no iPad capture needed; `--capture FILE` replays a recorded one instead). Console status on the strip name cells:

| Message | Meaning |
|---|---|
| `Bridge Ready / Waitng for EuCon` | Console claimed; EuControl has not connected yet (check EuControl's surface list) |
| `EuCon Connct` + all Custom Fader lights on | EuControl connected, no track data: no EUCON app in front (bring Pro Tools to the front, open a session). The soft key display's top row names the app that is in front |

The bridge recovers on its own from Pro Tools restarts, EuControl reconnects and the console's Ethernet adapter dropping.

### Testing without the console

`tools/live_test.py` runs the real bridge logic and EUCON server against the running EuControl/Pro Tools, with the
console's state held in memory and button presses simulated. It needs a throwaway session with Pro Tools frontmost, the
real bridge stopped, and EuControl pointed at the bridge, or `--as-ipad` when EuControl is still set to the iPad and
its app is closed. Each scenario puts back what it changes.

```sh
.venv/bin/python -m tools.live_test [--synthesized] [--as-ipad] [--scenarios mute,transport] [--drop GROUPS]
```

**Console/Pro Tools sync.** Every strip is drawn by one function (`bridge/strips.py`) from what EuControl reported.
Events repaint the part they change, and the whole surface is repainted every second (`SYNC_REFRESH_S`; the console
link only carries real changes). `tools/sync_check.py` replays a `--dump` recording through the bridge and checks
that the console state built from events equals a full repaint. Record sessions where you add, move or delete tracks
with `--dump`, then:

```sh
.venv/bin/python -m tools.sync_check captures/run/dumpN.bin
```

### What works (user-verified on hardware, 2026-11-16)

- **Strips:** faders both ways (touch, dB readout while touched), 6-char track names, Mute/Solo/Select (multi-select,
  solo-implied mute blinks), Rec Enable, Input Monitor, Auto mode cycle + Trim, automation LEDs, Bank/Nudge.
- **Meters:** stereo L/R on both columns; mono = level left + dynamics gain reduction right; clip LED.
- **Encoders:** pan mode only (mono on the lower knob; stereo L upper, R lower, R display-only).
- **EQ/DYN sections:** knobs, band In, LF/HF shape, section Bypass, plug-in name / value display, Output and GR meters;
  follow the focused track.
- **Global:** Play/Stop, Rew/FF (hold), main counter (bars|beats), automation mode switches (+ Do To All held), Solo Clear.

That list is the Python bridge on 2026-11-16; the Swift engine has moved on (Do To All / Selected, modifiers, Record/RTZ,
soft keys, folder / group / VCA spill). Status per manual feature: `docs/feature-checklist.md`; per console switch in
the Swift engine: `docs/switch-audit.md`. The monitor section is XMON-driven and out of scope.

## Swift port (`swift/`)

The engine is being ported to Swift for the single self-contained app (`docs/gui-app-plan.md`). `dcommand` reads the
same profile JSON and behaves like `python -m bridge`; replaying the recorded 2026-11-17 session leaves the console in
the identical state in both (`tools/state_dump.py` + the `ParityWithPython` test).

```sh
cd swift && swift test                      # offline tests incl. byte-level codec vectors and the Python parity replay
swift run dcommand --mapping ../captures/my-mapping.json [--dump ../captures/run/dumpN.bin]
```

`DCommandApp` is the self-contained app (SwiftUI, the engine runs inside it): console skeleton from the configured
units, strip templates and main-unit sections with each control's action on hover, an inspector for single / double /
hold, metering and preferences pages. The profile lives in `~/Library/Application Support/DCommand/profile.json` and
changes apply live.

```sh
swift run DCommandApp                       # needs the same /dev/bpf access as the bridge
swift run DCommandApp --snapshot /tmp/console.png   # render the console page offscreen (docs, locked screens)
```

## Analysis tools

```sh
.venv/bin/python analysis/inventory.py captures/*.pcap*               # what's on the wire
.venv/bin/python analysis/entropy.py   captures/artistctl__*.pcap*    # plaintext/compressed/encrypted per flow
.venv/bin/python analysis/diff.py IDLE ACTION [--flow SUBSTR]         # packets unique to an action
.venv/bin/python analysis/diff.py --values CAP_0 CAP_50 CAP_100 [--baseline IDLE] [--flow SUBSTR]
```

## Live capture (interactive)

The Pro Tools Mac sees all D-Command traffic itself, so no SPAN box is needed. Membership in the `access_bpf` group lets tcpdump run without sudo.

```sh
rm -f captures/live.cut
tcpdump -i en11 -U -w captures/live.pcap 'ether proto 0x885f or (vlan and ether proto 0x885f)'   # leave running
.venv/bin/python analysis/cut.py --discard          # drop whatever came before the action
# ...do one action on the console...
.venv/bin/python analysis/cut.py strip1_mute_press  # -> captures/dcmd__strip1_mute_press.pcap + decoded events
```

Wireshark: copy `dissectors/*.lua` into your personal Lua plugins folder
(Wireshark → About → Folders).

## D-Command driver tools

```sh
.venv/bin/python -m bridge.dcmd.echo --seconds 60        # claim both units; buttons/faders/knobs echo back
.venv/bin/python -m bridge.dcmd.demo --meter 0=10 --motor 0=772 --text 0=HELLO
.venv/bin/python -m unittest discover -s tests -t .      # offline regression tests (replay captures if present)
```

## Docs

- `docs/protocol-dcommand.md`, `docs/protocol-eucon.md`: field tables, each field tagged CONFIRMED or HYPOTHESIS.
- `docs/feature-checklist.md`: every D-Command feature from the manual with its bridge status.
- `docs/roadmap.md`: the features the bridge adds beyond the manual (soft keys by label, sends on faders, …).
- `docs/gui-app-plan.md`: the SwiftUI app and its design principles.
- `docs/dcommand-switch-map.md`: main-unit switch address → printed label.
- `docs/capture-requests.md`: captures and console checks for the next session.
- `docs/switch-audit.md`: every console switch against the Swift engine's defaults (bound, doable, blocked).

Captures (`captures/`) and the D-Command Guide PDF are not in the repo; tests that replay them skip without them.

## License

GPL-3.0, see `LICENSE`. Not affiliated with or endorsed by Avid Technology. Avid, Pro Tools, EUCON, EuControl,
D-Command and ICON are trademarks of their respective owners, used here only to describe compatibility.
