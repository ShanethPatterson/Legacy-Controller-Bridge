# captures/

Packet captures are gitignored; only this README is tracked.

## Naming convention

```
<device>__<action>__<notes>.pcapng
device: dcmd | artistctl | ctldesktop | ipadctl (Avid Control app on iPad)
```

Examples:

```
dcmd__coldboot_handshake__pt_launch.pcapng
dcmd__fader1_touch_move_release__slow_full_travel.pcapng
artistctl__eucontrol_launch__surface_powered_first.pcapng
artistctl__softkey_page1_key3.pcapng
```

- One action per capture. **The filename is the ground-truth label.**
- `unlabeled` in the action slot means the action is unknown. Nothing can be CONFIRMED
  about action semantics from such a file, only label-independent structure.
- Optional sidecar `<same-name>.txt` with wall-clock times of physical actions.
- `.pcap` and `.pcapng` are both accepted by the tools.

Pending requests: `docs/capture-requests.md`.
