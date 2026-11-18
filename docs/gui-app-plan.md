# GUI app and Swift: plan

## Decision (2026-11-16)

Keep the bridge in **Python** while protocol discovery is still going. Every session still turns up new message types
and parameters, and the Python bridge, analysis tools and capture workflow are what make that fast. Speed is no reason to
switch: the bridge adds about 0.2 ms, and the latency you can feel is EuControl's ~25 ms round trip, which the iPad sees
too.

Build the **GUI as a native SwiftUI app** that drives the Python bridge. Port the bridge core to Swift **after** the
protocol work is done (handshake synthesized, encoder modes captured). The tests and protocol docs then make the port
largely mechanical.

## Direction update (user, 2026-11-18)

**One self-contained Swift app**: the GUI and the console engine are the same program, not a GUI driving a separate
bridge process. The Python bridge stays the protocol reference and test harness (captures, `tools/sync_check.py`,
unit tests) until its behavior is ported; the "App v1" child-process design below is superseded by this.

- The main view is a **skeleton of the console**: zoom into a section to see its individual switches with their real
  printed labels; click one to change what it does.
- **Nothing hardcoded; all behavior programmable**: per control, commands for single press, double press and press and
  hold; commands that drive lights; flexible metering (what each meter shows).
- **Default profile = a D-Command**: it behaves like the stock console, plus a few quality-of-life additions layered on
  top (they never change stock behavior). Users are free to change anything.
- **Fader layouts**: users arrange strips freely, including blank faders anywhere; folder behavior to be designed.
- The goal is the intersection of simplicity and flexibility: fewest clicks for the common case, full depth available.

## Principles (user, 2026-11-18)

- **Up and running fast:** a sensible default for everything, so a new user plugs in and mixes with no setup.
- **Power to customize:** almost all console behavior is an assignable action (switches, soft keys, modes,
  preferences), so the bridge holds no hardcoded per-command logic. Example: the console's Save switch is mapped to
  EuControl's soft key labelled "Save" and its LED mirrors that key's light; nothing in the bridge knows what Save does.
- **Fewer clicks:** learn mode (press the switch), pickers filled from what EuControl actually reports (soft key labels).
- Soft keys: the D-Command's own soft keys are assignable like any switch; offer auto-match by name to EuControl's soft
  keys, ship a default assignment set, and (if EuControl's export format allows) an importable soft-key page holding
  everything the defaults use.

Feature list: `docs/roadmap.md`.

## App v1 (SwiftUI, macOS menu-bar app)

- **Run/stop the bridge** as a child process (`python -m bridge … --mapping <file>`). Show its status lines (the same
  states as the console messages: Bridge Ready, EuCon Connct, track data) and errors parsed from the log. Offer launch at
  login.
- **Mapping editor:** a picture of the main unit's panels (from `docs/dcommand-switch-map.md`), each switch showing its
  printed label and assigned action, and an action picker built from `bridge/mapping.py` ACTIONS. It saves the JSON
  described in `docs/mapping.md`.
- **Preferences pane:** the same file's `"prefs"` section (`docs/mapping.md`), e.g. bank justification (left/right).
  Choices come from `bridge/mapping.py` PREF_CHOICES.
- **Learn mode:** press a console switch to select it in the editor. This needs the bridge to report switch presses,
  e.g. a `--events` JSON-lines output (a small bridge change).

## Bridge prerequisites for the app

1. Status output in a machine-readable form (JSON lines on stdout or a local socket) instead of log scraping.
2. Mappings beyond main-unit switches: strip switches, encoder modes, section switches.
3. A synthesized handshake (`docs/handshake-synthesis.md`), so the app need not ship or find a private iPad capture.

## Swift port (started 2026-11-18, user: "port the engine to Swift first")

`swift/` is a Swift package: `DCommandKit` (the engine) + `dcommand` (CLI, like `python -m bridge`) + Swift Testing
tests ported from `tests/`. Order: pure leaf modules (constants, taper, text, meters, D-Command codec, unit state,
events) → EUCON framing and handshake → BPF raw socket → console session/worker → EUCON server + Bonjour → bridge
logic (hardware, profile, gestures, strips, encoders, sections, sends, soft keys) → CLI. The Python bridge stays the
reference until both behave identically on recorded dumps (`tools/sync_check.py` replays).

From 2026-11-18 (after parity) new features land in Swift only; the Python bridge stays the protocol lab (capture
analysis, `tools/pt_probe.py`, `tools/sync_check.py`, `tools/state_dump.py`) and the parity reference for what it has.

Status 2026-11-18: all modules ported (`swift/Sources/DCommandKit`: codec, unit state, events, BPF socket, console
session/worker, EUCON framing/handshake/surface, Network.framework server + Bonjour, profile, gestures, strips,
encoders, sections, sends, folders, front app; `dcommand` CLI). Byte-exact on the captured vectors; the full recorded
session ends in the same console state as the Python bridge. Not yet run against the console or EuControl.

## Swift port (original plan)

The pieces map directly: BPF raw socket (`ioctl` + `read` via Darwin), the D-Command codec and session, EUCON
framing and server (Network.framework), Bonjour (`NetService`/`NWListener` instead of `dns-sd`). Port module by module
against the same unit tests, rewritten as XCTest from the Python ones, and keep the Python bridge as the reference until
both behave identically on recorded dumps.
