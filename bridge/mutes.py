"""Mute/solo bookkeeping for every track in the session (on screen or not).

EuControl reports solo-implied mutes as plain mute=1. ICON/D-Command flash implied mutes, so a mute counts as explicit
when no solo is active or when the console's mute switch was pressed just before (EXPLICIT_MUTE_WINDOW_S).
"""

from __future__ import annotations

import time

from bridge.constants import EXPLICIT_MUTE_WINDOW_S, LED_OFF, LED_ON


class MuteSolo:
    def __init__(self) -> None:
        self.muted: set[int] = set()                  # tracks with mute state 1
        self.soloed: set[int] = set()
        self.explicit_mutes: set[int] = set()
        self.mute_pressed_at: dict[int, float] = {}

    def mute_pressed(self, track: int) -> None:
        self.mute_pressed_at[track] = time.monotonic()

    def update_mute(self, track: int, muted: bool) -> None:
        pressed = time.monotonic() - self.mute_pressed_at.get(track, 0.0) < EXPLICIT_MUTE_WINDOW_S
        (self.muted.add if muted else self.muted.discard)(track)
        if not self.soloed or pressed:            # no solo active, or the user pressed it: a real mute
            (self.explicit_mutes.add if muted else self.explicit_mutes.discard)(track)

    def update_solo(self, track: int, soloed: bool) -> None:
        (self.soloed.add if soloed else self.soloed.discard)(track)

    def mute_led(self, track: int, blink_on: bool) -> int:
        if track not in self.muted:
            return LED_OFF
        implied = self.soloed and track not in self.explicit_mutes
        return LED_ON if not implied or blink_on else LED_OFF
