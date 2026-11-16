# dcommand-bridge

A native Apple Silicon bridge that lets a Digidesign D-Command drive Pro Tools by emulating
EUCON Artist Series surfaces. All protocol work is clean-room and wire-level only, built from
captures of owned hardware. No Avid binaries are disassembled, decompiled, or patched.

## Setup

```sh
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
```

## Analysis tools

```sh
.venv/bin/python analysis/inventory.py captures/*.pcap*               # what's on the wire
.venv/bin/python analysis/entropy.py   captures/artistctl__*.pcap*    # plaintext/compressed/encrypted per flow
.venv/bin/python analysis/diff.py IDLE ACTION [--flow SUBSTR]         # packets unique to an action
.venv/bin/python analysis/diff.py --values CAP_0 CAP_50 CAP_100 [--baseline IDLE] [--flow SUBSTR]
```

## Live capture (interactive)

The Pro Tools Mac sees all D-Command traffic itself, so no SPAN box is needed. Membership in the `access_bpf` group lets tcpdump run without sudo.

```sh
rm -f captures/live.cut
tcpdump -i en11 -U -w captures/live.pcap 'ether proto 0x885f or (vlan and ether proto 0x885f)'   # leave running
.venv/bin/python analysis/cut.py --discard          # drop whatever came before the action
# ...do one action on the console...
.venv/bin/python analysis/cut.py strip1_mute_press  # -> captures/dcmd__strip1_mute_press.pcap + decoded events
```

Wireshark: copy `dissectors/*.lua` into your personal Lua plugins folder
(Wireshark → About → Folders).

## Bridge (Phase 3: native D-Command driver)

```sh
.venv/bin/python -m bridge.dcmd.echo --seconds 60        # claim both units; buttons/faders/knobs echo back
.venv/bin/python -m bridge.dcmd.demo --meter 0=10 --motor 0=772 --text 0=HELLO
.venv/bin/python -m unittest discover -s tests -t .      # offline regression tests (replay captures if present)
```

## Docs

- `docs/protocol-dcommand.md`, `docs/protocol-eucon.md`: field tables, each field tagged CONFIRMED or HYPOTHESIS.
- `docs/capture-requests.md`: captures needed next, in priority order.
