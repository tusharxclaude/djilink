# djilink

Turns the **Link** button on a DJI Mic Mini 2 USB receiver into a key press on macOS, for example as a dictation trigger (Wispr Flow, Superwhisper, etc.). No Bluetooth.

The receiver sends **Volume Up** over USB HID when Link is pressed. djilink seizes that device (so the volume doesn't change) and sends the key you choose. There is a menu bar app and a command-line tool.

## App

> **Warning:** don't double-press Link. That switches the mic to Bluetooth.

Pre-release, for Apple silicon Macs with macOS 15 or later. Download it from [Releases](https://github.com/tusharxclaude/djilink/releases). It isn't notarized, so macOS blocks the first launch: open it once, then choose **Open Anyway** in System Settings > Privacy & Security.

To build it yourself you need Xcode 26 or later (the Command Line Tools alone cannot build SwiftUI):

```sh
sh scripts/build-app.sh
open build/djilink.app
```

- **When Pressed** (default fn): fn, right Command, right Control, right Shift, a recorded shortcut, or Off. A press is sent immediately. With Off the receiver is released and Link changes the volume again.
- It needs **Input Monitoring** and **Accessibility** (System Settings > Privacy & Security).
- If the command-line login agent is installed, the app offers to replace it: it stops the agent, moves its plist to the Trash and imports its shortcut into When Pressed.
- Optional press sound and open at login, both off by default.
- The app is signed with your Apple Development identity if you have one, otherwise ad hoc (`DJILINK_SIGN_IDENTITY` overrides). With an ad hoc signature, expect to grant the permissions again after each rebuild.
- The picture is a drawing. If `Local/device.png` exists (ignored by git), the build uses it instead.

To remove it: turn off Open at login, quit, and delete the app.

## Command line

The released version (v0.1.0):

```sh
curl -fsSL https://raw.githubusercontent.com/tusharxclaude/djilink/v0.1.0/install.sh | sh
```

Add `DJILINK_AGENT=1` before the final `sh` to start it at login. From a checkout, `sh install.sh` builds that checkout into `~/.local/bin/djilink`. Don't run the tool and the app at the same time: only one can hold the receiver.

```sh
djilink --list                                   # show DJI HID devices and product IDs
djilink                                          # Link -> Option+Space
djilink --keycode 105 --flags ""                 # Link -> F13
djilink --keycode 49 --flags command,shift       # Link -> Cmd+Shift+Space
djilink --product 0x4011                         # pick a different receiver
djilink --log-events                             # checkout only, not in v0.1.0: print events, send no keys
```

- `--keycode N`: macOS virtual key code (Space 49, Return 36, F13 105, F14 107, F15 113).
- `--flags a,b`: `option`, `command`, `control`, `shift`.
- `--no-seize`: don't seize the device (volume will also change).

The command-line tool cannot send a modifier on its own (fn, right Command); the app can. Uninstall it with `sh uninstall.sh`.

## Limits

- Only Link sends an event. Power sends nothing to the host.
- No push-to-talk (hold). On a real receiver a single press was seen as a Volume Up press and release 1 ms apart, so press length isn't available. Use a toggle shortcut.
- Tested on the Mic Mini 2 receiver (vendor `0x2ca3`, product `0x4011`) with the v0.1.0 tool. The app only opens product `0x4011`.

## Not yet tested on hardware

Only opening and seizing the receiver, detecting a conflict with the older command-line tool, and receiving a single press have been verified on a real receiver. Still untested:

- a Link press sending its key through the app, from start to finish;
- unplug and replug, and conflicts with apps other than the older command-line tool;
- whether fn and the right-hand modifiers trigger your dictation app;
- the permission flow, open at login, and replacing the old agent.

`swift test` covers key event contents, argument and plist parsing.

---

DJI and DJI Mic are trademarks of their owner, used here only to say what this works with. djilink is not affiliated with or endorsed by DJI.
