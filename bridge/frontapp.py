"""The frontmost macOS application's name, from the built-in `lsappinfo` (needs no Accessibility/Automation permission;
EuControl only names EUCON apps and reports everything else as "Connected")."""

from __future__ import annotations

import asyncio
import logging
import re
from collections.abc import Callable

from bridge.constants import FRONT_APP_POLL_S

log = logging.getLogger(__name__)
DISPLAY_NAME = re.compile(r'"LSDisplayName"="(.*)"')


async def _run(*args: str) -> str:
    proc = await asyncio.create_subprocess_exec(*args, stdout=asyncio.subprocess.PIPE,
                                                stderr=asyncio.subprocess.DEVNULL)
    out, _ = await proc.communicate()
    return out.decode(errors="replace").strip()


async def front_app_name() -> str | None:
    asn = await _run("lsappinfo", "front")
    if not asn:
        return None
    match = DISPLAY_NAME.search(await _run("lsappinfo", "info", "-only", "name", asn))
    return match.group(1) if match else None


async def watch(on_change: Callable[[str], None]) -> None:
    """Call on_change with the frontmost app's name whenever it changes."""
    last = None
    while True:
        try:
            name = await front_app_name()
        except OSError as e:                       # lsappinfo missing or not runnable: stop quietly, nothing to show
            log.warning("front application unavailable (%s)", e)
            return
        if name and name != last:
            last = name
            on_change(name)
        await asyncio.sleep(FRONT_APP_POLL_S)
