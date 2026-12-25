# HoldPad

Hold a key and your Mac's trackpad becomes a control pad. Let go and it is a trackpad again.

![The pad, with a volume slider in use](docs/indicator-pad.png)

While you hold the key (right ⌘ unless you change it):

- **Edges are sliders.** Volume, brightness, keyboard brightness, scroll, zoom, apps, tabs, desktops, undo/redo, moving through a video, or two actions of your own. Left, right and bottom, each as wide as you like.
- **The top is a row of buttons.** Tap one, or slide across and lift on the one you want. Slide down off the row to run nothing. Up to eight. Rows of three or fewer can have different widths.
- **The middle is for drawing.** Circle, Check and Z are ready to use. Teach it a one-stroke shape by drawing it three times, then draw it to run an action. If a drawing is not a clear match, nothing happens.
- **Two or more fingers stay with macOS**, and so does an ordinary click in the middle.

Each app can have its own layout. Layouts can be exported and imported, and there are eleven templates to start from. Any part you switch off goes back to being plain trackpad.

![Layout settings](docs/settings-layouts.png)

## Download

For Apple silicon and Intel Macs with macOS 14 or later.

1. Download the `HoldPad` zip from the [latest release](https://github.com/Ninjacat10/HoldPad/releases/latest) and unzip it.
2. Drag **HoldPad** into your **Applications** folder.
3. Open it once. macOS will say it cannot check the app. Click **Done**, not Move to Trash.
4. Open **System Settings > Privacy & Security**, scroll down to **Security**, and click **Open Anyway** next to HoldPad.
5. Confirm that you want to open it, and enter your Mac password if asked.

You only do this once for each version you download. HoldPad then sits in the menu bar at the top of the screen. Hold the right ⌘ key and slide a finger up the right edge of the trackpad: the volume should change.

**No Open Anyway button?** It goes away about an hour after you try to open the app. Open HoldPad again, then look again.

**Why does macOS block it?** Notarizing an app takes a paid Apple developer account, and HoldPad does not have one, so Apple has not checked this download. Only continue if you trust it. The code is all here to read, and you can build it yourself instead.

## Build

You need macOS 14 or later and Apple's Command Line Tools (`xcode-select --install`). Xcode is not required.

```bash
./scripts/build-app.sh
```

Move `dist/HoldPad.app` to Applications and open it. HoldPad lives in the menu bar.

### Permission

HoldPad works without any special permission for volume, brightness, playback, moving through videos, switching apps, Mission Control, and opening apps, links and Shortcuts.

Anything that presses keys (copy, tabs, scroll, zoom, shortcuts, typed text) needs macOS's Accessibility permission. Screenshots work either way, but without the permission they open the macOS screenshot toolbar instead of taking the picture at once. So does hiding clicks: without it, a tap or click on the pad can also click what is under the pointer. Settings has a button that asks for it.

In macOS 27.3 and later the permission may be called System & App Protection Override. [Apple describes it](https://support.apple.com/en-us/149699) as access to all your data and everything you do, so allow it only if you want those extras and trust the build you are running.

The build script signs the app ad hoc, so macOS treats every rebuild as a new app: remove the old entry and allow it again. To avoid that, sign with a certificate of your own:

```bash
SIGN_IDENTITY="Apple Development: …" ./scripts/build-app.sh
```

## Privacy

HoldPad has no network code. Touches are used as they arrive and are never stored; taught shapes are saved as outlines. It watches modifier keys and the mouse, not what you type. Settings are in `~/Library/Application Support/HoldPad/settings.json`.

## Good to know

- macOS has no public API for touches outside an app's own window. HoldPad reads them through the private `MultitouchSupport` framework, sets brightness through `DisplayServices`, and controls playback through `MediaRemote`. A macOS update could break any of them, and the App Store does not allow them.
- If "Open at login" is refused after you update and move HoldPad, macOS still has an entry for the old copy. Remove HoldPad in **System Settings > General > Login Items & Extensions**, then add it again with **+**.
- Many actions press the standard keyboard shortcut, so they do nothing if you have changed or turned off that shortcut.
- Play/Pause, Next and Previous control whatever macOS considers to be playing, in any app or browser. Where there is no next or previous track, they skip 10 seconds instead. A few players do not take part in this system, and those cannot be controlled.
- "Move Through Video" goes 5 seconds per step in whatever is playing. Since macOS 15.4 only Apple's own programs may read the playback position, so HoldPad asks `osascript`, which is part of macOS, for it. It reads the position, length, speed and supported commands, not what is playing. This too could stop working after a macOS update.

## Development

| | |
|---|---|
| `Sources/HoldPadCore` | Touch tracking, zones, shape matching, settings. No system calls. |
| `Sources/HoldPad` | The app: trackpad reader, event tap, actions, indicator, settings window. |
| `Sources/HoldPadChecks` | Checks for the core. |

```bash
swift run HoldPadChecks
```

```bash
swift run HoldPad --diagnose      # what the app can see on this Mac, and live touches
```

```bash
swift run HoldPad --render docs   # redraw the pictures in this file
```

## License

[MIT](LICENSE). HoldPad is an independent project, inspired by ZincWolf Trackpad and not affiliated with it. It contains none of its code or artwork.
