# The app: direction and principles

## Decisions

- **One self-contained Swift app** (user, 2026-11-18): the SwiftUI GUI and the console engine (`DCommandKit`) are one
  program. `dcommand` is the same engine headless.
- **New features land in Swift only.** The Python bridge stays the protocol lab (capture analysis, `tools/pt_probe.py`,
  `tools/sync_check.py`, `tools/state_dump.py`) and the parity reference for what it has: the recorded 2026-11-17
  session ends in the same console state in both (`ParityWithPython`).
- Speed was never the reason to port: the bridge adds about 0.2 ms; the latency you can feel is EuControl's ~25 ms
  round trip, which the iPad sees too.

## Direction (user, 2026-11-18)

- The main view is a **skeleton of the console**: zoom into a section to see its switches with their printed labels;
  click one to change what it does.
- **Nothing hardcoded; all behavior programmable**: per control, actions for single press, double press and hold;
  actions that drive lights; flexible metering (what each meter shows).
- **Default profile = a D-Command**: stock behavior plus a few quality-of-life additions that never change it.
- **Fader layouts**: strips arranged freely, blanks anywhere.
- The intersection of simplicity and flexibility: fewest clicks for the common case, full depth available.

## Principles (user, 2026-11-18)

- **Up and running fast:** a sensible default for everything; plug in and mix with no setup.
- **Power to customize:** almost all console behavior is an assignable action (switches, soft keys, modes,
  preferences), so the engine holds no hardcoded per-command logic. Example: the Save switch is bound to EuControl's
  soft key labelled "Save" and its LED mirrors that key's light; nothing in the engine knows what Save does.
- **Fewer clicks:** learn mode (press the switch), pickers filled from what EuControl actually reports.
- **Soft keys:** the D-Command's own soft keys are assignable like any switch, with auto-match by name to EuControl's
  soft keys and a shipped default set.

Status and what's next: `docs/feature-matrix.md`.
