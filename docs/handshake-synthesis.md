# Handshake synthesis: what the replayed iPad script contains, and how to replace it

Goal: build the surface's handshake from data instead of replaying an iPad capture
(`captures/ipadctl__app_connect__pt_front_29trk_fader_view__fader1_move.pcap`), so the bridge does not depend on a
private capture and cannot replay stale, session-specific ids. This was the root cause of the 2026-11-16 "EuControl
went quiet" failure, where the replayed track subscriptions named dead object ids.

Status (2026-11-16, 21:10–21:20, live against EuControl + Pro Tools, TEST session, no console):
**the replayed init/tail is not needed for the core features.** Dropping each group alone and then all of them at once
(`--drop views,state,slots,descriptor`: greeting + reply only) still gave 32 track names, meters, mute/solo,
Do to All, Option+Shift solo, play/stop, loop, automation cycle and the Option fader reset (all live scenarios in
`tools/live_test.py`). `--synthesized` (bridge/eucon/handshake.py) builds exactly that from a reply template and
passes the same scenarios. **Correction 2026-11-17:** that run's "meters" check counted the 0x95 clip-flag stream. With the console attached it
was clear that without the replayed `00` state records EuControl sends no `9a` meter containers, only verbose per-track
`87 01 03 00 …` messages (48 B, object, `08 00 30 0f`, centi-dB level). Bisection (replay minus one group): minus
`state` → 8 × `9a`, 9,614 × `87`; minus `views` or `descriptor` → `9a` as normal. The synthesized handshake now sends
those nine fixed state records (`handshake.INIT_STATE`) and gets `9a` meters (2,613 in 18 s, no `87`).
**2026-11-17: verified on the console** (meters, EQ and Dynamics knobs, user). The built handshake is now the default.

Earlier note: **Not yet verified without the replay: EQ/DYN knob pages** (the TEST session's focused
track had no plug-ins, and the bridge's knob messages use ctx `f88d98`, which the replay may register). Verify on the
console before making `--synthesized` the default.

## What is replayed today (offline inventory, 2026-11-16)

`bridge.eucon.script.load()` strips user actions, the goodbye and per-track subscriptions (82 params 2/3). What is left:

| Part | Size | Content | Session-specific? |
|------|------|---------|-------------------|
| greeting | 8 B | `00 03 1c 00 00000000` | no |
| reply (`0b`) | 80 B | surface identity: lmac, IP, flags | personalized at runtime (lmac, IP, name) |
| init | 102 msgs, 2.9 KB | `0d` device descriptor (1028 B, name "Avid Control-E6F3"), 36 × `88`, 43 × `8d`, 22 × `00` | descriptor name personalized; `88`/`8d` carry iPad-chosen 3-byte ids |
| tail | 316 msgs, 6.9 KB | 216 × `88`, 26 × `00`, ~70 × `8d` (re-sent on each focus change) | same |
| `82` | **0** | all stripped (user actions, subscriptions) | n/a |

### `88` slot registrations

`88 [id 3B] 00000018 [type u32] [ffffffff or 0] [slot u32] 00000000` (24 B).

| id (iPad-chosen) | type 2 (`ffffffff`) slots | type 3 (`0`) slots |
|------------------|---------------------------|--------------------|
| `d5e105` (init) | 0–1 | 0–11 |
| `2b6936` | 2–23 (init), 0–23 (tail) | 0–11 (tail) |
| `0d292e`, `207f07` (tail) | 0–23 | 0–11 |

HYPOTHESIS: type 2 registers 24 fader-strip slots and type 3 registers 12 knob slots, for view/context `id`. The ids also
appear as the `ctx` field of `8d` messages (`0d292e`, `f88d98`, `4b0154`) and as the flags of the iPad's subscriptions
(`7c 01 54`). So they are surface-side handles that the surface invents. EuControl does not issue them; they never
appear in its stream (E11 check).

### `8d` view messages

Kinds `06` (×~60), `0a` (×~40) and `0b` group 4 (×~20, "enter channel view"), each with a context id. The bridge's own
knob-page code uses ctx `f88d98`, which is fixed across iPad sessions.

### `00` state records

`00 [grp] [idx] [sub] [u32 value]`: groups `05` (`75`, `6a`, `c9`), `03` (`11`, `12`) and `13` (`a0`, `a1`, `a4`). The
meaning is unknown. Group `06` is transport (E11).

## Bisection plan (needs the user: EuControl + Pro Tools running, console attached)

`python -m bridge --capture … --drop GROUP[,GROUP]` leaves whole replay groups out (`state`, `descriptor`, `controls`,
`slots`, `views`). For each run, note: does EuControl connect, do names/faders arrive (status → track data), do meters
arrive, do EQ/DYN pages fill (log "page EQ -> labels"), and do transport and counter work.

1. `--drop views`: expect the EQ/DYN page switching to break (the bridge still sends its own `8d` page commands), fader
   data unaffected.
2. `--drop state`: unknown effect.
3. `--drop slots`: HYPOTHESIS: no strip/knob data at all (no registered slots).
4. `--drop descriptor`: HYPOTHESIS: EuControl rejects or mislabels the surface.
5. Then drop sub-ranges inside the group that matters (e.g. only the tail's `88`s), the way the goodbye message was
   found by automated bisection in Phase 4.

Each run takes about 30 s (restart the bridge, wait for "track data", check the log), so the whole plan is about 15 minutes.

## Synthesis design (after bisection)

- **Builder module** `bridge/eucon/handshake.py`: `build(lmac, ip, name) -> SurfaceScript` that emits the greeting,
  reply, descriptor template (name patched), `88` registrations for our own ids (24 fader slots + 12 knob slots per
  context the bridge uses) and the minimal `8d`/`00` set the bisection shows is required.
- **Constant blobs** (descriptor body, reply flags) are kept as hex constants copied from the user's own capture, as
  data, and tagged by capture file. They are not reproduced from any binary.
- **Switch-over:** keep `--capture` replay as the fallback; add `--synthesized`; compare dumps of both runs on the same
  session (`--dump`) until they behave the same; then make synthesized the default.
