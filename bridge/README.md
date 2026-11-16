# bridge/

Empty until Phase 3. Planned module layout:

| Module | Phase | Responsibility |
|--------|-------|----------------|
| `l2io.py` | 3 | Raw Ethernet send/receive via BPF (`/dev/bpf*`, root). No kexts. |
| `dcmd/codec.py` | 3 | D-Command header + record encode/decode, checksum. |
| `dcmd/session.py` | 3 | Discovery, bind handshake, seq/ack, retransmit, keepalive. |
| `dcmd/surface.py` | 3 | Typed console model: faders, touch, switches, LEDs, encoders, displays, meters. |
| `eucon/…` | 4 | EUCON transport, discovery/announcement, emulated Artist Mix ×N and Artist Control. Layout fixed once the Phase 1 gate passes. |
| `mapping.py` + `config.toml` | 5 | D-Command control → emulated EUCON control mapping. |
| `__main__.py` | 5 | Daemon entry point. |
