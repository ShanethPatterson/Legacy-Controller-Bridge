# GUI app: six design ideas

Design sketches for the SwiftUI companion app (`docs/gui-app-plan.md`). Each runs the bridge as a child process and edits
the mapping JSON (`docs/mapping.md`). Features are from `docs/roadmap.md`; actions and preferences from
`bridge/mapping.py` (`ACTIONS`, `softkey.<bank>.<key>`, `PREF_CHOICES`). Nothing here is decided.

## What the bridge has today, and what every idea needs from it

Today: `python -m bridge --mapping <file>` reads `{"prefs": {...}, "main_unit": {"a/b": action}}` **once at start**;
a bad entry stops it with an error naming the entry. Only main-unit switches are mappable. The only preference is
`bank_align` (`left`/`right`). Status is log lines plus console display messages (Bridge Ready, EuCon Connct). It needs
the `access_bpf` group (README). Soft key actions are by position (`softkey.02.01` = Save); by-label (`softkey:Save`) is
in progress.

Bridge changes the ideas below depend on (shared, listed once):

| # | Change | Needed for |
|---|--------|------------|
| B1 | `--events`: JSON lines on stdout (`status`, `error`, `switch` press with address, `softkeys` labels/lights, later `plugin` parameter names) | status without log scraping, learn mode, pickers |
| B2 | Control on stdin: `learn on/off` (swallow presses while learning, so pressing Play does not play), `reload` | learn mode, save without restart |
| B3 | `python -m bridge.mapping --schema`: ACTIONS, PREF_CHOICES, defaults as JSON | app never hardcodes the action list |
| B4 | `softkey:<label>` actions + LED mirroring | soft keys by label (🔨) |
| B5 | `sends_align` in PREF_CHOICES | Sends on faders (🔨) |
| B6 | New mapping sections: strip switches, section switches, `plugins` | anything beyond main-unit switches; plug-in maps (needs Inserts capture decoded) |

Without B2 `reload`, "save" means restart the bridge (EuControl reconnects from scratch; a few seconds). Without B1,
learn mode and EuControl-filled pickers are not possible; the app can still edit the file.

Switch labels come from `docs/dcommand-switch-map.md`, where many are HYPOTHESIS. Any idea that shows printed labels should
show that status, and learn mode doubles as the way to confirm them.

---

## 1. Console Twin

A to-scale picture of the main unit's panels (Transport, Soft Keys, Global Controls, EQ, DYN, Session, Window, Nudge/Bank,
Zoom, Modifiers). Every switch shows its printed label and, under it, its assigned action. Click a switch (or press it on
the console) and an inspector on the right shows the action picker. This is the editor `gui-app-plan.md` describes.

```
+-------------------------------------------------------------------------+
| ● Bridge running · EuCon Connct · 32 tracks      [Learn ◉] [Defaults ↺] |
+------------------------------------------------------+------------------+
|  SOFT KEYS (1f)                                      | 1e/05  "Save"    |
|  [Save ][Undo ][Loop ][ ... 24 keys ...         ]    | Session panel    |
|  [ML1 ][ML2 ][ML3 ][ML4 ][ML5 ][ML6 ]  Func          | label: HYPOTHESIS|
|                                                      |------------------|
|  SESSION (1e)        WINDOW (1d)      NUDGE/BANK (13)| Action           |
|  [Undo][Save*][...]  [Mix][Edit][..]  [◀][▶][◀◀][▶▶]  | (•) Soft key     |
|                                                      |   [Save      ▾]  |
|  TRANSPORT (18)                                      | ( ) Transport    |
|  [⏮][⏪][⏩][⏹][▶][●]                                    | ( ) Automation   |
|                                                      | ( ) None         |
|  * = changed from default                            | [Reset to default]|
+------------------------------------------------------+------------------+
```

- **New user:** opens nothing; defaults already run. If they open the twin, it is a readable map of what each switch
  does.
- **Power user:** Learn on, press a console switch, pick an action, next switch. Changed switches are marked `*`; one
  click resets a switch or the whole panel.
- **Serves best:** soft keys by label (picker lists EuControl's labels), D-Command soft keys with their 6-char displays,
  default assignment set, later strip/section switches (B6).
- **Trade-offs:** most work (panel artwork for every main-unit switch); a picture is slow for bulk changes ("all 24 soft keys");
  layout must change when B6 adds strips and sections. Best discoverability.
- **SwiftUI:** `NavigationSplitView` (panels sidebar, twin, inspector) or `.inspector`. Panels as `Grid`/`LazyVGrid` of
  buttons, not a free `Canvas`, so each switch is a real accessible control; positions from a bundled JSON generated from
  `dcommand-switch-map.md`. `@Observable` model loaded from B3 schema + the user file. Learn: B1 `switch` event selects
  the button; B2 `learn on` while the window is key.

## 2. Menu Bar Only

No main window. A `MenuBarExtra` with status, start/stop, the preferences as inline pickers, and one "Assign next
press…" command. Editing is one switch at a time from the menu; the file stays the source of truth for anything else.

```
 ◉ (menu bar icon: green running / amber waiting for EuControl / red error)
 +-----------------------------------------+
 | Bridge running · EuCon Connct           |
 | 32 tracks · bank 1–24                   |
 |-----------------------------------------|
 | Stop Bridge                         ⌘.  |
 | Bank alignment        [Left | Right]    |
 | Sends alignment       [Left | Right]    |  (B5)
 |-----------------------------------------|
 | Assign Next Press…                      |  -> popover: "Press a switch"
 | Recent: 1e/05 Save → softkey:Save       |     then a searchable action list
 |-----------------------------------------|
 | Open Mapping File  ·  Reveal Log        |
 | Launch at Login ✓        Quit           |
 +-----------------------------------------+
```

- **New user:** install, the bridge starts at login with defaults. Nothing else to see.
- **Power user:** "Assign Next Press…", press the switch, type to filter actions, Return. Bulk edits go in the JSON
  (opened in their editor; the app watches the file and reloads).
- **Serves best:** run/stop/status, `bank_align`, `sends_align`, quick one-off reassignments.
- **Trade-offs:** least code and fewest clicks for the common case; no overview of the mapping; plug-in maps and soft-key
  pages do not fit in a menu.
- **SwiftUI:** `MenuBarExtra(.window)` style for pickers; `SMAppService.mainApp` for launch at login; `Process` + `Pipe`
  reading B1 lines with `FileHandle.bytes.lines`; `DispatchSource.makeFileSystemObjectSource` on the mapping file,
  then B2 `reload` (or restart). `LSUIElement` so there is no Dock icon.

## 3. First-Run Guide

A checklist window that walks the setup that actually trips people up, then hands off to a small editor. Each step
checks itself; the user only acts on steps that fail. After setup, the same checks run on every launch and the window
reappears only when one fails.

```
+--------------------------------------------------------------+
| Set up D-Command bridge                              2 of 6  |
|--------------------------------------------------------------|
| ✓ Python bridge found (bundled venv)                         |
| ✓ You are in the access_bpf group                            |
| ● Close the Avid Control app (EuControl accepts one)  [Check]|
| ○ Pro Tools in EUCON mode                                     |
| ○ Bridge connected to EuControl (EuCon Connct)               |
| ○ Soft keys: match 18 of 24 by name           [Review…]      |
|--------------------------------------------------------------|
| Optional: bank alignment  (•) Left  ( ) Right                |
|                                   [Skip]   [Continue]        |
+--------------------------------------------------------------+
```

- **New user:** follows ticks to a running bridge; the last step auto-matches D-Command soft keys to EuControl soft keys of
  the same name and shows only the unmatched ones.
- **Power user:** skips the guide; gets a plain editor (any of the other ideas) afterwards.
- **Serves best:** "up and running fast", auto-match soft keys by name, default assignment set, importable soft-key page
  (a step that offers the file, once its format is known).
- **Trade-offs:** solves onboarding only, so it must be paired with an editor. Some checks need detection the bridge does
  not do: whether Avid Control is running (app can check `NSWorkspace.runningApplications`), whether Pro Tools is in
  EUCON mode (only inferable from B1 `status` reaching EuCon Connct / track data).
- **SwiftUI:** a `Window` scene with a `List` of `@Observable` check items, each an `async` probe; `access_bpf` via
  `getgrouplist`; bridge readiness from B1 `status`. Auto-match needs B1 `softkeys` + B4. Store "setup done" in
  `@AppStorage`.

## 4. Command Palette

Keyboard-first. The main window is a `Table` of every switch (address, printed label, panel, action, changed?), with a
⌘K palette that accepts both search and commands. Learn mode drops the pressed switch straight into the palette.

```
+----------------------------------------------------------------------+
| Filter: [soft            ]  ☐ changed only        ● Running  [Learn] |
|----------------------------------------------------------------------|
| Address | Label         | Panel     | Action          | ✱            |
| 1f/00   | (cat key 1)   | Soft Keys | softkey.02.00   |              |
| 1f/01   | (cat key 2)   | Soft Keys | softkey:Undo    | ✱            |
| 1e/05   | Save          | Session   | softkey:Save    | ✱            |
| 18/06   | Play          | Transport | transport.play  |              |
|----------------------------------------------------------------------|
|  ⌘K  > 1e/05 softkey:Sa▏                                            |
|        softkey:Save          (EuControl, page 1, lit)                |
|        softkey:Save As…      (EuControl, page 1)                     |
+----------------------------------------------------------------------+
```

- **New user:** sees the defaults as a list; can ignore the palette. Learn → press → type two letters → Return is about
  five keystrokes per switch.
- **Power user:** multi-select rows and assign in one go (e.g. the 24 category keys to a range of soft keys), sort by
  action to find duplicates, copy rows as JSON.
- **Serves best:** bulk soft-key assignment, all of `ACTIONS`, any future mappable section (B6 adds rows, not artwork).
- **Trade-offs:** cheap to build and scales with B6; no spatial picture, so it relies on printed labels (some
  HYPOTHESIS) to orient; less inviting for non-keyboard users.
- **SwiftUI:** `Table` with `KeyPathComparator` sorting and multi-selection; palette as a `.sheet` or overlay with
  `TextField` + `List`, fuzzy matching in Swift over B3 actions plus B1 soft-key labels; `.searchable` for the filter;
  `commands { CommandMenu }` for shortcuts; `Settings` scene for prefs.

## 5. Profiles

The unit of work is a named profile: a complete mapping file (prefs + assignments). The window lists profiles, shows each
as a diff against the defaults, and switches between them. Editing happens inside a profile with any editor above.

```
+-------------------+--------------------------------------------------+
| PROFILES          | Mixing                       [Make Active] [⋯]    |
| ● Mixing (active) |--------------------------------------------------|
|   Editing         | Based on: Defaults            bank_align: right  |
|   Shane – film    | 7 changes from defaults:                         |
|   Defaults 🔒     |   1e/05 Save     softkey.02.01 → softkey:Save    |
|                   |   1f/00 cat 1    softkey.02.00 → softkey:Undo    |
|                   |   10/2e Solo Clr solo_clear    → none            |
| [+] [Duplicate]   |   …                                              |
| [Import…] [Export]|  [Edit…]   [Revert change]   [Compare with ▾]    |
+-------------------+--------------------------------------------------+
```

- **New user:** "Defaults" is active and locked; nothing to do. Sharing a setup is Export → send file → Import.
- **Power user:** duplicate a profile per workflow, compare two, revert single changes. Profiles store only overrides
  (the JSON format already works that way), so defaults improve under them.
- **Serves best:** default assignment set (a locked profile), sharing, keeping experiments separate.
- **Trade-offs:** switching profile today is a bridge restart; switching from the console (e.g. a soft key) needs a new
  action plus B2 `reload <file>`. Auto-switching per Pro Tools session needs the session name from EuControl, which the
  bridge does not decode. Adds a concept a single-setup user never needs.
- **SwiftUI:** `NavigationSplitView` over a folder of JSON files in Application Support; `FileDocument`/`ReferenceFileDocument`
  for import/export with `.fileImporter`/`.fileExporter`; diff computed against B3 defaults; `Transferable` for drag-out.

## 6. Plug-in Map Workbench

A dedicated window for the plug-in roadmap: for a plug-in EuControl reports, show its parameter names on the left and the
console's EQ and DYN section knobs/switches on the right. Auto-match proposes assignments by name; the user reviews.
Also sets the plug-in's main control for the strip encoder.

```
+----------------------+--------------------------------------------------+
| PLUG-INS SEEN        | Acustica EQ          [Auto-match] [Apply] [Revert]|
|  ● Acustica EQ  (map)|--------------------------------------------------|
|    Pro-C 2      (auto)| PARAMETERS          ->  EQ SECTION (1a)         |
|    LA-2A style  (none)|  Mid Low Gain   ─────▶  [MF Gain ◎]  92% name   |
|                      |  Mid Low Freq   ─────▶  [MF Freq ◎]  88% name   |
| filter: [      ]     |  Air Shelf      ?       [HF Gain ◎]  unmatched  |
|                      |  Output         ─────▶  [Out     ◎]  manual     |
|                      |--------------------------------------------------|
|                      | Main control on strip encoder: [Threshold ▾]     |
+----------------------+--------------------------------------------------+
```

- **New user:** never opens it; EuControl's own EQ/Dynamics mapping and the shipped main-control defaults apply.
- **Power user:** pick a plug-in, Auto-match, fix the red rows by dragging, Apply. Learn mode works on knobs: turn a
  console knob to select its slot.
- **Serves best:** custom plug-in maps, auto-match by parameter name, per-plug-in main encoder control.
- **Trade-offs:** ⛔ cannot be built until the Inserts capture is decoded and the bridge can read parameter names (B1
  `plugin`) and apply a `plugins` mapping section (B6). Highest value for the user's own problem (Acustica), narrowest
  audience.
- **SwiftUI:** `NavigationSplitView`; two `List`s with `.draggable`/`.dropDestination` and connecting lines drawn in a
  `Canvas` overlay (or skip the lines and show the target in a column, which is simpler); name matching in Swift
  (normalized tokens, synonyms table in a constants file) or in the bridge so both share it.

---

## Comparison

| | 1 Twin | 2 Menu bar | 3 Guide | 4 Palette | 5 Profiles | 6 Workbench |
|---|---|---|---|---|---|---|
| Time to first mix | n/a (editor) | best | best on a fresh Mac | n/a (editor) | n/a | n/a |
| Clicks per reassignment | low (learn) | lowest | — | lowest (keys) | via editor | low (auto-match) |
| Overview of mapping | best | none | none | good | diff only | per plug-in |
| Bulk edits | poor | none (JSON) | — | best | copy profiles | per plug-in |
| Build cost | high | low | medium | low | medium | high, blocked |
| Scales to B6 sections | redraw art | n/a | n/a | add rows | yes | is B6 |
| Bridge changes | B1–B4 | B1, B2 | B1, B4 | B1–B4 | B2, B3 | B1, B6 + Inserts decode |

## Recommendation

Build the **Menu Bar** app (2) first as the shell: it delivers "up and running fast" with no window at all, and its
needs (B1 status events, B2 reload) are the same groundwork every other idea uses. Add the **Command Palette** table (4)
as the first editor: it is cheap, learn mode makes it the fewest-clicks path to assign a switch, it covers bulk soft-key
work, and new mappable sections (B6) only add rows. Fold the **Guide** (3) in as a failing-checks list in the menu, not
a wizard, so it costs nothing when setup is fine. Keep the **Console Twin** (1) as the second editor view over the same
model once strips and sections are mappable and more switch labels are CONFIRMED, since its artwork is the most
expensive part and is cheapest to draw once. **Profiles** (5) reduce to Open/Save As/Export until someone needs more than
one setup. Build the **Workbench** (6) when the Inserts capture is decoded; it is the reason plug-in maps exist, and
its match logic should live in the bridge so the Swift port inherits it.
