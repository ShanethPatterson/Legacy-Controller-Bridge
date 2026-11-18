# Contributing (for D-Command owners)

This bridge is built from what consoles and EuControl do on the wire, nothing else: no Avid binaries are opened,
decompiled or patched, and no SDK is used. Every protocol fact in `docs/protocol-*.md` names the capture or live test
it came from and is tagged CONFIRMED or HYPOTHESIS. Most HYPOTHESIS tags need a console owner, not a developer.

Ways to help, most valuable first:

1. **Run the console test plan** (`docs/console-test-plan.md`) and report what passed and failed, with the time
   (hh:mm:ss) of anything wrong. Run the CLI with `--dump captures/run/dumpN.bin` so the session can be replayed.
2. **Confirm switch addresses.** In the console's switch test mode a switch shows its region and id (= the wire
   address in decimal). `docs/dcommand-switch-map.md` lists every guess and its "Doubts" section the open ones
   (EQ/DYN Page and Cycle, Auto Write To, Escape/Enter, Footswitch).
3. **Make a problem report.** App: Preferences → *Make a problem report* writes a Desktop folder (recent log, your
   profile, what the console showed, the session summary). Attach it to an issue; nothing is sent anywhere by the app.
4. **Share captures from other EUCON surfaces** if you have one: an Avid S1, Dock or the Avid Control app connected
   to EuControl, recorded with `tcpdump -i <iface> -w file.pcap host <surface IP>` while you narrate what you press
   (with times). An S1 capture of its Sends / Inserts knob sets unblocks per-strip Sends, Inserts and Flip
   (`docs/capture-requests.md`, N0). Do not send captures from sessions you can't share.
5. **Share plug-in maps.** The app's *Plug-in maps* page edits which parameter each EQ / Dynamics knob drives; your
   profile's `plugin_maps` section can become a shipped default for that plug-in.
6. **Report your hardware**: unit models and firmware, a second fader module, a D-Control. The engine takes any mix of
   units (`units` preference) but has only met one D-CMD-M and one D-CMD-F.

Code: Swift package in `swift/` (DCommandKit engine, `dcommand` CLI, DCommandApp). `swift test` runs offline;
`DCOMMAND_LIVE=1 swift test --filter Live` runs against a live EuControl + Pro Tools (use a throwaway session: it
mutes, solos, moves faders and puts them back). Keep changes small and the code minimal; constants live in
`Constants.swift`; protocol facts go in the docs with their source.
