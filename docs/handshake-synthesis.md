# Handshake synthesis: what the built surface handshake contains, and why

The bridge builds its EUCON surface handshake from data (`bridge/eucon/handshake.py`, `EUCON/Handshake.swift`)
instead of replaying an iPad capture, so it needs no private capture and cannot replay stale, session-specific ids.
Replayed track subscriptions naming dead object ids caused the 2026-11-16 "EuControl went quiet" failure.
`--capture FILE` (Python) still replays a recorded handshake.

## What it sends

- **Greeting** `00 03 1c 00 00000000` and the **reply** (`0b`, 80 B: surface identity, personalized at runtime with lmac,
  IP and name).
- **Nine fixed `00` state records** (`handshake.INIT_STATE`). Without them EuControl sends no `9a` meter containers,
  only verbose per-track `87 01 03 00 …` messages (48 B, object, `08 00 30 0f`, centi-dB level): bisection on
  2026-11-17 (replay minus `state` → 8 × `9a`, 9,614 × `87`; minus `views` or `descriptor` → `9a` as normal). With them:
  2,613 `9a` in 18 s, no `87`.
- Nothing else: dropping the replay's views, slots and descriptor (greeting + reply only) still gave track names,
  faders, mute/solo, Do To All, transport, loop, automation and the Option fader reset (2026-11-16, live).

**Verified on the console 2026-11-17** (meters, EQ and Dynamics knobs); the default since.

## What the iPad's handshake contained (offline inventory, 2026-11-16)

| Part | Size | Content |
|------|------|---------|
| init | 102 msgs, 2.9 KB | `0d` device descriptor (1028 B, name "Avid Control-E6F3"), 36 × `88`, 43 × `8d`, 22 × `00` |
| tail | 316 msgs, 6.9 KB | 216 × `88`, 26 × `00`, ~70 × `8d` (re-sent on each focus change) |

**`88` slot registrations:** `88 [id 3B] 00000018 [type u32] [ffffffff or 0] [slot u32] 00000000` (24 B).

| id (iPad-chosen) | type 2 (`ffffffff`) slots | type 3 (`0`) slots |
|------------------|---------------------------|--------------------|
| `d5e105` (init) | 0–1 | 0–11 |
| `2b6936` | 2–23 (init), 0–23 (tail) | 0–11 (tail) |
| `0d292e`, `207f07` (tail) | 0–23 | 0–11 |

HYPOTHESIS: type 2 registers 24 fader-strip slots and type 3 registers 12 knob slots, for view/context `id` (the
per-strip knob-set experiment in `docs/capture-requests.md` N0). The ids also appear as the `ctx` field of `8d`
messages (`0d292e`, `f88d98`, `4b0154`) and as the flags of the iPad's subscriptions (`7c 01 54`): surface-side
handles the surface invents. EuControl does not issue them; they never appear in its stream (E11 check).

**`8d` view messages:** kinds `06` (×~60), `0a` (×~40) and `0b` group 4 (×~20, "enter channel view"), each with a
context id. The bridge's knob-page code uses ctx `f88d98`, fixed across iPad sessions.

**`00` state records:** `00 [grp] [idx] [sub] [u32 value]`: groups `05` (`75`, `6a`, `c9`), `03` (`11`, `12`) and `13`
(`a0`, `a1`, `a4`); meaning unknown. Group `06` is transport (E11).

Constant blobs (reply flags, state records) are hex copied from the user's own capture, as data, tagged by capture;
nothing is reproduced from any binary.
