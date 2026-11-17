"""Main-unit switch -> action mapping: the user-assignable layer (groundwork for a GUI editor).

A mapping is JSON: {"main_unit": {"18/06": "transport.play", ...}} with switch addresses as "a/b" hex (the console's
switch test mode shows them as rgn/id in decimal). Entries in a user file override the defaults; "none" unassigns.

    python -m bridge.mapping            # print the default mapping (a starting point for a custom file)
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from bridge.constants import (
    AUTO_LATCH, AUTO_OFF, AUTO_READ, AUTO_TOUCH, AUTO_WRITE, BANK_LEFT, BANK_RIGHT, CONSOLE_TRANSPORT,
    CONSOLE_TRANSPORT_HOLD, DO_TO_ALL, DO_TO_SELECTED, GLOBAL_AUTO_MODES, GLOBAL_AUTO_TRIM, MOD_CMD, MOD_CTRL,
    MOD_OPTION, MOD_SHIFT, NUDGE_LEFT, NUDGE_RIGHT, SOLO_CLEAR, TRANSPORT_FF, TRANSPORT_LOOP, TRANSPORT_PLAY,
    TRANSPORT_REWIND, TRANSPORT_STOP,
)

Address = tuple[int, int]
NONE = "none"

TRANSPORT_ACTIONS = {"transport.play": TRANSPORT_PLAY, "transport.stop": TRANSPORT_STOP, "transport.loop": TRANSPORT_LOOP}
TRANSPORT_HOLD_ACTIONS = {"transport.rewind": TRANSPORT_REWIND, "transport.ff": TRANSPORT_FF}
AUTOMATION_ACTIONS = {"automation.write": AUTO_WRITE, "automation.touch": AUTO_TOUCH, "automation.read": AUTO_READ,
                      "automation.latch": AUTO_LATCH, "automation.off": AUTO_OFF}
HELD_ACTIONS = ("do_to_all", "do_to_selected", "modifier.shift", "modifier.ctrl", "modifier.option", "modifier.cmd")
BANK_ACTIONS = ("bank.left", "bank.right", "nudge.left", "nudge.right")
ACTIONS = (*TRANSPORT_ACTIONS, *TRANSPORT_HOLD_ACTIONS, *AUTOMATION_ACTIONS, "automation.trim", "solo_clear",
           *HELD_ACTIONS, *BANK_ACTIONS)


def _defaults() -> dict[Address, str]:
    by_button = {v: k for k, v in {**TRANSPORT_ACTIONS, **TRANSPORT_HOLD_ACTIONS}.items()}
    by_mode = {v: k for k, v in AUTOMATION_ACTIONS.items()}
    out = {a: by_button[b] for a, b in (CONSOLE_TRANSPORT | CONSOLE_TRANSPORT_HOLD).items()}
    out |= {a: by_mode[m] for a, m in GLOBAL_AUTO_MODES.items()}
    out |= {GLOBAL_AUTO_TRIM: "automation.trim", SOLO_CLEAR: "solo_clear", DO_TO_ALL: "do_to_all",
            DO_TO_SELECTED: "do_to_selected", MOD_SHIFT: "modifier.shift", MOD_CTRL: "modifier.ctrl",
            MOD_OPTION: "modifier.option", MOD_CMD: "modifier.cmd", BANK_LEFT: "bank.left",
            BANK_RIGHT: "bank.right", NUDGE_LEFT: "nudge.left", NUDGE_RIGHT: "nudge.right"}
    return out


DEFAULT_MAPPING: dict[Address, str] = _defaults()


def parse_address(text: str) -> Address:
    a, b = text.split("/")
    return int(a, 16), int(b, 16)


def format_address(address: Address) -> str:
    return f"{address[0]:02x}/{address[1]:02x}"


def load(path: str | Path | None) -> dict[Address, str]:
    """Defaults, overridden by the user's file. Raises ValueError naming any unknown action or bad address."""
    mapping = dict(DEFAULT_MAPPING)
    if path is None:
        return mapping
    entries = json.loads(Path(path).read_text()).get("main_unit", {})
    for key, action in entries.items():
        try:
            address = parse_address(key)
        except ValueError:
            raise ValueError(f"{path}: bad switch address {key!r} (expected 'a/b' hex, e.g. '18/06')") from None
        if action == NONE:
            mapping.pop(address, None)
        elif action in ACTIONS:
            mapping[address] = action
        else:
            raise ValueError(f"{path}: unknown action {action!r} for {key}; known: {', '.join(ACTIONS)}")
    return mapping


def dump(mapping: dict[Address, str]) -> str:
    return json.dumps({"main_unit": {format_address(a): act for a, act in sorted(mapping.items())}}, indent=2)


if __name__ == "__main__":
    sys.stdout.write(dump(DEFAULT_MAPPING) + "\n")
