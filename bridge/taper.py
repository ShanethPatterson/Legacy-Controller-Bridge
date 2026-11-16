"""Fader position conversion between the D-Command (0..1023) and EUCON (0..1023) through Pro Tools' dB law.

Piecewise-linear between measured anchors (constants.TAPER_ANCHORS), so equal dB maps to equal dB.
"""

from __future__ import annotations

from bisect import bisect_right

from bridge.constants import TAPER_ANCHORS

_DCMD = [a[1] for a in TAPER_ANCHORS]
_EUCON = [a[2] for a in TAPER_ANCHORS]


def _interp(x: int, xs: list[int], ys: list[int]) -> int:
    i = min(max(bisect_right(xs, x) - 1, 0), len(xs) - 2)
    x0, x1, y0, y1 = xs[i], xs[i + 1], ys[i], ys[i + 1]
    return round(y0 + (y1 - y0) * (x - x0) / (x1 - x0))


def dcmd_to_eucon(position: int) -> int:
    return _interp(position, _DCMD, _EUCON)


def eucon_to_dcmd(value: int) -> int:
    return _interp(value, _EUCON, _DCMD)
