# EUCON protocol notes

Status tags follow docs/protocol-dcommand.md (CONFIRMED with a cited capture, or HYPOTHESIS).

## Sources

None yet. No EUCON captures have been provided.

## Phase 1 gate (unanswered)

| Question | Answer | Evidence |
|----------|--------|----------|
| Transport (L2 / UDP / TCP, ports) | UNKNOWN | needs R10 |
| Discovery mechanism (mDNS service types, broadcast) | UNKNOWN | needs R10 |
| Plaintext vs compressed vs encrypted | UNKNOWN | `analysis/entropy.py` on R10 |
| Device authentication (challenge/response, serial whitelist, signed handshake) | UNKNOWN | R10 + R11 (two power-ups; compare for nonces) |

If any of these come back as encrypted or authenticated, stop: the project scope changes.

## Leads (not evidence)

- S1 (a D-Command capture) shows the host querying mDNS for `_ProToolsClient._tcp.local.` and `_pace-licensed._tcp.local.`. Those are Pro Tools / licensing services and say nothing about EUCON. They're noted here only so that R10 filtering doesn't mistake them for EUCON traffic.
