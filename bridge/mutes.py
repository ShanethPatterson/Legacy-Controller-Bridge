"""Mute/solo bookkeeping for every track in the session (on screen or not), keyed by EuControl object id: track
numbers change whenever a track is inserted or moved in Pro Tools (dump 66), object ids last the whole connection.

EuControl reports solo-implied mutes as plain mute=1. ICON/D-Command flash implied mutes, so a mute counts as explicit
when no solo is active or when the console's mute switch was pressed just before (EXPLICIT_MUTE_WINDOW_S).
"""

from __future__ import annotations

import time

from bridge.constants import EXPLICIT_MUTE_WINDOW_S, LED_OFF, LED_ON


class MuteSolo:
    def __init__(self) -> None:
        self.muted: set[int] = set()                  # objects with mute state 1
        self.soloed: set[int] = set()
        self.explicit_mutes: set[int] = set()
        self.mute_pressed_at: dict[int, float] = {}

    def mute_pressed(self, obj: int) -> None:
        self.mute_pressed_at[obj] = time.monotonic()

    def update_mute(self, obj: int, muted: bool) -> None:
        pressed = time.monotonic() - self.mute_pressed_at.get(obj, 0.0) < EXPLICIT_MUTE_WINDOW_S
        (self.muted.add if muted else self.muted.discard)(obj)
        if not self.soloed or pressed:            # no solo active, or the user pressed it: a real mute
            (self.explicit_mutes.add if muted else self.explicit_mutes.discard)(obj)

    def update_solo(self, obj: int, soloed: bool) -> None:
        (self.soloed.add if soloed else self.soloed.discard)(obj)

    def forget(self, obj: int) -> None:
        for table in (self.muted, self.soloed, self.explicit_mutes):
            table.discard(obj)
        self.mute_pressed_at.pop(obj, None)

    def mute_led(self, obj: int, blink_on: bool) -> int:
        if obj not in self.muted:
            return LED_OFF
        implied = self.soloed and obj not in self.explicit_mutes
        return LED_ON if not implied or blink_on else LED_OFF
