"""Single / double / hold presses of switches whose mapping uses double or hold. Other switches never pass through
here, so they keep firing on the press itself with no added latency. "instant" keeps that for a switch with a double
too: the single fires at once, and a quick second press runs the double instead of a second single."""

from __future__ import annotations

import asyncio
from collections.abc import Callable

from bridge.constants import DOUBLE_PRESS_S, HOLD_S

Fire = Callable[[object, str], None]          # (switch, "press" | "double" | "hold")


class Gestures:
    def __init__(self, loop: asyncio.AbstractEventLoop, fire: Fire, double_s: float = DOUBLE_PRESS_S,
                 hold_s: float = HOLD_S):
        self.loop, self.fire, self.double_s, self.hold_s = loop, fire, double_s, hold_s
        self.single: dict[object, asyncio.TimerHandle] = {}   # first tap waiting to see whether a second follows
        self.holding: dict[object, asyncio.TimerHandle] = {}
        self.consumed: set[object] = set()                    # this press already became a double or a hold

    def feed(self, switch: object, pressed: bool, kinds: set[str]) -> None:
        if pressed:
            if (first := self.single.pop(switch, None)) is not None:
                first.cancel()
                self._fire(switch, "double")
            elif "hold" in kinds:
                self.holding[switch] = self.loop.call_later(self.hold_s, self._fire, switch, "hold")
            return
        if (timer := self.holding.pop(switch, None)) is not None:
            timer.cancel()
        if switch in self.consumed:
            self.consumed.discard(switch)
        elif "double" in kinds and "instant" in kinds:
            self.fire(switch, "press")
            self.single[switch] = self.loop.call_later(self.double_s, self.single.pop, switch, None)
        elif "double" in kinds:
            self.single[switch] = self.loop.call_later(self.double_s, self._single, switch)
        else:
            self.fire(switch, "press")

    def _single(self, switch: object) -> None:
        del self.single[switch]
        self.fire(switch, "press")

    def _fire(self, switch: object, kind: str) -> None:
        self.holding.pop(switch, None)
        self.consumed.add(switch)
        self.fire(switch, kind)
