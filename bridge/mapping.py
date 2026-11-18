"""The profile: switch -> action mapping and preferences, the user-assignable layer (edited by the GUI app).

JSON: {"main_unit": {"18/06": "transport.play", ...}, "strip": {"45": "track.mute", ...}, "prefs": {...}}. Main-unit
switches are "a/b" hex (the console's switch test mode shows them as rgn/id in decimal); strip switches are the switch
byte in hex, the same on every strip (the strip template). Entries override the defaults; "none" unassigns. A value
may be {"press": ..., "double": ..., "hold": ...} instead of an action.

    python -m bridge.mapping            # print the default mapping (a starting point for a custom file)
"""

from __future__ import annotations

import json
import sys
from dataclasses import dataclass, field
from pathlib import Path

from bridge.constants import (
    AUTO_LATCH, AUTO_OFF, AUTO_READ, AUTO_TOUCH, AUTO_WRITE, BANK_LEFT, BANK_RIGHT, CONSOLE_FUNC_KEYS, CONSOLE_SOFTKEYS,
    CONSOLE_TRANSPORT, CONSOLE_TRANSPORT_HOLD, DEFAULT_UNITS, DO_TO_ALL, DO_TO_SELECTED, GLOBAL_AUTO_MODES, GLOBAL_AUTO_TRIM, MOD_CMD,
    MOD_CTRL, MOD_OPTION, MOD_SHIFT, NUDGE_LEFT, NUDGE_RIGHT, SOFTKEY_BANK_COMMANDS, SOFTKEY_BANK_MEMLOC, SOFTKEY_PANEL,
    SOLO_CLEAR, TRANSPORT_FF, TRANSPORT_LOOP, TRANSPORT_PLAY, TRANSPORT_REWIND, TRANSPORT_STOP,
    SWITCH_AUTO_MODE, SWITCH_AUTO_TRIM, SWITCH_INPUT_MONITOR, SWITCH_MUTE, SWITCH_REC_ENABLE, SWITCH_SELECT, SWITCH_SENDS,
    SWITCH_SOLO,
)
from bridge.hardware import Hardware

Address = tuple[int, int]
NONE = "none"

TRANSPORT_ACTIONS = {"transport.play": TRANSPORT_PLAY, "transport.stop": TRANSPORT_STOP, "transport.loop": TRANSPORT_LOOP}
TRANSPORT_HOLD_ACTIONS = {"transport.rewind": TRANSPORT_REWIND, "transport.ff": TRANSPORT_FF}
AUTOMATION_ACTIONS = {"automation.write": AUTO_WRITE, "automation.touch": AUTO_TOUCH, "automation.read": AUTO_READ,
                      "automation.latch": AUTO_LATCH, "automation.off": AUTO_OFF}
SOFTKEY_PREFIX = "softkey."               # "softkey.<bank>.<key>", hex, e.g. "softkey.02.01" = EuControl Save
SOFTKEY_LABEL_PREFIX = "softkey:"         # "softkey:<label>", the EuControl soft key with that label, e.g. "softkey:Save"
HELD_ACTIONS = ("do_to_all", "do_to_selected", "modifier.shift", "modifier.ctrl", "modifier.option", "modifier.cmd")
BANK_ACTIONS = ("bank.left", "bank.right", "nudge.left", "nudge.right")
GESTURES = ("press", "double", "hold", "instant")   # instant: true = the single fires at once even with a double
TRACK_ACTIONS = ("track.mute", "track.solo", "track.select", "track.rec", "track.input", "track.automation",
                 "track.trim", "track.sends_on_faders", "track.folder_spill",
                 "track.folder_open")          # strip switches: act on that strip's track
ACTIONS = (*TRANSPORT_ACTIONS, *TRANSPORT_HOLD_ACTIONS, *AUTOMATION_ACTIONS, "automation.trim", "solo_clear",
           *HELD_ACTIONS, *BANK_ACTIONS, *TRACK_ACTIONS)


def _defaults() -> dict[Address, str]:
    by_button = {v: k for k, v in {**TRANSPORT_ACTIONS, **TRANSPORT_HOLD_ACTIONS}.items()}
    by_mode = {v: k for k, v in AUTOMATION_ACTIONS.items()}
    out = {a: by_button[b] for a, b in (CONSOLE_TRANSPORT | CONSOLE_TRANSPORT_HOLD).items()}
    out |= {a: by_mode[m] for a, m in GLOBAL_AUTO_MODES.items()}
    out |= {(SOFTKEY_PANEL, k): softkey_action(SOFTKEY_BANK_COMMANDS, k) for k in range(CONSOLE_SOFTKEYS)}
    out |= {(SOFTKEY_PANEL, a): softkey_action(SOFTKEY_BANK_MEMLOC, n) for n, a in enumerate(CONSOLE_FUNC_KEYS)}
    out |= {GLOBAL_AUTO_TRIM: "automation.trim", SOLO_CLEAR: "solo_clear", DO_TO_ALL: "do_to_all",
            DO_TO_SELECTED: "do_to_selected", MOD_SHIFT: "modifier.shift", MOD_CTRL: "modifier.ctrl",
            MOD_OPTION: "modifier.option", MOD_CMD: "modifier.cmd", BANK_LEFT: "bank.left",
            BANK_RIGHT: "bank.right", NUDGE_LEFT: "nudge.left", NUDGE_RIGHT: "nudge.right"}
    return out


def softkey_action(bank: int, key: int) -> str:
    return f"{SOFTKEY_PREFIX}{bank:02x}.{key:02x}"


def parse_softkey(action: str) -> tuple[int, int] | None:
    """(bank, key) for a 'softkey.BB.KK' action, else None."""
    if not action.startswith(SOFTKEY_PREFIX):
        return None
    try:
        bank, key = (int(x, 16) for x in action[len(SOFTKEY_PREFIX):].split("."))
    except ValueError:
        return None
    return (bank, key) if 0 <= bank <= 0xFF and 0 <= key <= 0xFF else None


def softkey_label(action: str) -> str | None:
    return action[len(SOFTKEY_LABEL_PREFIX):] if action.startswith(SOFTKEY_LABEL_PREFIX) else None


def is_action(action: str) -> bool:
    return action in ACTIONS or parse_softkey(action) is not None or bool(softkey_label(action))


DEFAULT_MAPPING: dict[Address, str] = _defaults()
DEFAULT_STRIP: dict[int, str] = {SWITCH_MUTE: "track.mute", SWITCH_SOLO: "track.solo", SWITCH_SELECT: "track.select",
                                 SWITCH_REC_ENABLE: "track.rec", SWITCH_INPUT_MONITOR: "track.input",
                                 SWITCH_AUTO_MODE: "track.automation", SWITCH_AUTO_TRIM: "track.trim"}
DEFAULT_STRIP_GESTURES: dict[int, dict] = {SWITCH_SENDS: {"double": "track.sends_on_faders", "instant": True},
                                           SWITCH_SELECT: {"double": "track.folder_spill", "instant": True}}
MAIN, STRIP = "main_unit", "strip"
DEFAULTS = {MAIN: DEFAULT_MAPPING, STRIP: DEFAULT_STRIP}
DEFAULT_GESTURES = {MAIN: {}, STRIP: DEFAULT_STRIP_GESTURES}


def parse_address(text: str) -> Address:
    a, b = text.split("/")
    return int(a, 16), int(b, 16)


def format_address(address: Address) -> str:
    return f"{address[0]:02x}/{address[1]:02x}"


def _entries(path: str | Path, section: str) -> dict:
    """One section's switches as {gesture: action}; a plain string is the press action."""
    out = {}
    for key, value in json.loads(Path(path).read_text()).get(section, {}).items():
        try:
            address = parse_address(key) if section == MAIN else int(key, 16)
        except ValueError:
            raise ValueError(f"{path}: bad {section} switch {key!r} (expected hex, e.g. "
                             f"{'18/06' if section == MAIN else '45'})") from None
        binding = value if isinstance(value, dict) else {"press": value}
        for gesture, action in binding.items():
            if gesture not in GESTURES:
                raise ValueError(f"{path}: unknown gesture {gesture!r} for {key}; known: {', '.join(GESTURES)}")
            if gesture == "instant":
                if not isinstance(action, bool):
                    raise ValueError(f"{path}: 'instant' for {key} must be true or false")
            elif not (action == NONE or is_action(action)):
                raise ValueError(f"{path}: unknown action {action!r} for {key}; known: {', '.join(ACTIONS)}, "
                                 f"{SOFTKEY_LABEL_PREFIX}<label> or {SOFTKEY_PREFIX}<bank>.<key> (hex)")
        out[address] = binding
    return out


def load(path: str | Path | None, section: str = MAIN) -> dict:
    """Press actions: the defaults, overridden by the user's file. Raises ValueError naming any bad entry."""
    mapping = dict(DEFAULTS[section])
    for switch, binding in (_entries(path, section) if path else {}).items():
        if binding.get("press", NONE) == NONE:
            mapping.pop(switch, None)
        else:
            mapping[switch] = binding["press"]
    return mapping


def load_gestures(path: str | Path | None, section: str = MAIN) -> dict:
    """Double-press and hold actions: the defaults, overridden per switch by the user's file."""
    gestures = {s: dict(g) for s, g in DEFAULT_GESTURES[section].items()}
    for switch, binding in (_entries(path, section) if path else {}).items():
        merged = {**gestures.get(switch, {}), **{g: a for g, a in binding.items() if g != "press"}}
        gestures[switch] = {g: a for g, a in merged.items() if a not in (NONE, False)}
    return {s: g for s, g in gestures.items() if g}


DEFAULT_PREFS = {"bank_align": "left", "sends_align": "right", "meter_mono": "level_gr", "meter_stereo": "lr",
                 "meter_range": "full", "units": list(DEFAULT_UNITS)}
PREF_CHOICES = {"bank_align": ("left", "right"),   # right: a session smaller than the surface ends on the last strip
                "sends_align": ("left", "right"),  # which end of the surface shows sends on faders
                "meter_mono": ("level_gr", "level", "gr"),      # strip meter columns for a mono track
                "meter_stereo": ("lr", "lr_gr", "sum_gr"),      # ... for a stereo track (lr_gr: GR over both)
                "meter_range": ("full", "compact")}             # compact: level in the green zone, GR in the yellow


def load_prefs(path: str | Path | None) -> dict:
    """Preferences from the same file ({"prefs": {...}}), over the defaults; bad names or values are rejected.
    "units" lists the console units left to right (bridge/hardware.py)."""
    prefs = dict(DEFAULT_PREFS)
    if path is None:
        return prefs
    for name, value in json.loads(Path(path).read_text()).get("prefs", {}).items():
        if name == "units":
            Hardware(tuple(value))
        elif name not in PREF_CHOICES or value not in PREF_CHOICES[name]:
            raise ValueError(f"{path}: bad preference {name!r}={value!r}; allowed: {PREF_CHOICES}")
        prefs[name] = value
    return prefs


@dataclass
class Profile:
    main: dict[Address, str] = field(default_factory=lambda: dict(DEFAULT_MAPPING))
    main_gestures: dict[Address, dict[str, str]] = field(default_factory=dict)
    strip: dict[int, str] = field(default_factory=lambda: dict(DEFAULT_STRIP))
    strip_gestures: dict[int, dict[str, str]] = field(default_factory=lambda: dict(DEFAULT_STRIP_GESTURES))
    prefs: dict = field(default_factory=lambda: dict(DEFAULT_PREFS))


def load_profile(path: str | Path | None) -> Profile:
    return Profile(load(path), load_gestures(path), load(path, STRIP), load_gestures(path, STRIP), load_prefs(path))


def dump() -> str:
    return json.dumps({"prefs": DEFAULT_PREFS,
                       MAIN: {format_address(a): act for a, act in sorted(DEFAULT_MAPPING.items())},
                       STRIP: {f"{b:02x}": act for b, act in sorted(DEFAULT_STRIP.items())}}, indent=2)


if __name__ == "__main__":
    sys.stdout.write(dump() + "\n")
