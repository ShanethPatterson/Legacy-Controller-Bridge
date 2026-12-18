# Contributing

Every protocol fact in `docs/protocol-*.md` names the capture or live test it came from and is tagged CONFIRMED or
HYPOTHESIS. Most HYPOTHESIS tags need a console owner, not a developer. Most valuable first:

1. **Run the console test plan** (`docs/console-test-plan.md`) and report what passed and failed, with the time
   (hh:mm:ss) of anything wrong. Run the CLI with `--dump captures/run/dumpN.bin` so the session can be replayed.
2. **Confirm switch addresses.** The console's switch test mode shows each switch's region and id (= the wire address
   in decimal). Open ones: the "Doubts" section of `docs/dcommand-switch-map.md`.
3. **Problem reports.** App: Preferences → *Make a problem report* writes a Desktop folder (log, profile, console
   state, session summary). Attach it to an issue; the app sends nothing anywhere.
4. **Captures from other EUCON surfaces** (S1, Dock, Avid Control app):
   `tcpdump -i <iface> -w file.pcap host <surface IP>` while you narrate what you press, with times. An S1 capture of
   its Sends / Inserts knob sets unblocks per-strip Sends, Inserts and Flip (`docs/capture-requests.md`, N0). Only
   share sessions you can share.
5. **Plug-in maps.** Your profile's `plugin_maps` (the app's *Plug-in maps* page) can become a shipped default.
6. **Your hardware**: unit models, firmware, more fader modules, a D-Control. The engine takes any mix of units but has
   only met one D-CMD-M and one D-CMD-F.

Code: keep changes small and minimal; constants live in `Constants.swift`; protocol facts go in the docs with their
source. No photos in the repo: cite hardware checks by description.
