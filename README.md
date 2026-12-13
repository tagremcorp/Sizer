<p align="center"><img src="docs/icon.png" width="160" alt="Sizer icon"></p>

# Sizer

**Move and resize any window from the keyboard: halves, quarters, full screen, center, other monitors and other Spaces.**

Sizer is a small native macOS menu bar app. Press a shortcut and the window in front snaps to the left half, the top-right quarter, the full screen, the next display, and so on.

> **Status: v1.0.0, in daily use.** Every resize action is tested on real windows. Moving windows between monitors and between Spaces still needs testing on a Mac with two displays and two Spaces. See [Limitations](#limitations).

## Why it exists

Sizer replaces **SizeUp** (Irradiated Software), which was used every day on this Mac. SizeUp's last version, 1.7.4, is Intel-only and runs on Apple silicon only through Rosetta, which Apple is phasing out. No Apple silicon version is planned.

Sizer has the same actions with the same default shortcuts. If SizeUp was used on the Mac, Sizer copies its shortcuts, split positions and options on first launch, so nothing needs to be relearned or set up again. Sizer contains no SizeUp code or artwork.

## Shortcuts

| Action | Default shortcut |
|---|---|
| Left / Right half | ⌃⌥⌘ ← / → |
| Top / Bottom half | ⌃⌥⌘ ↑ / ↓ |
| Upper Left quarter | ⌃⌥⇧ ← |
| Upper Right quarter | ⌃⌥⇧ ↑ |
| Lower Left quarter | ⌃⌥⇧ ↓ |
| Lower Right quarter | ⌃⌥⇧ → |
| Full Screen (fills the screen, not macOS full-screen mode) | ⌃⌥⌘ M |
| Center (no resize) | ⌃⌥⌘ C |
| SnapBack | ⌃⌥⌘ / |
| Previous / Next Monitor | ⌃⌥ ← / → |
| Previous / Next Space | ⌃⌘ ← / → |
| Space Above / Below | ⌃⌘ ↑ / ↓ |

Every action is also in the menu bar menu. **SnapBack** returns a window to where it was before a run of Sizer actions: center a small chat window, make it full screen to read, then SnapBack puts it back in its corner. Pressing SnapBack again switches between the last two places.

## Features

- **Respects the menu bar and Dock** on every display.
- **Windows that can't resize** (dialogs, fixed-size or maximum-size windows) are centered in the half or quarter instead of hanging off it.
- **Multiple monitors.** Next/Previous Monitor keeps the window's relative position and, optionally, scales it to the other display's size.
- **Spaces.** Next/Previous Space carries the window to the neighbouring Space and switches there.
- **Preferences:** record any shortcut; change where the split and quarter actions divide the screen; screen-edge margins and a gap between windows; *move on first press, resize on second*; keep windows in bounds; the on-screen badge; open at login; **Import from SizeUp**; Restore Defaults.
- **Universal app** for Apple silicon and Intel. No dependencies.
- **Scriptable:** `open -g "sizer://do/Left"` (any action name, spaces optional) and `open "sizer://prefs"`.

## Requirements

- macOS 14 Sonoma or later. Developed and tested on macOS 27 (Apple silicon); Intel and older macOS versions are built for but untested.
- **Accessibility** permission, which every app needs to move other apps' windows.

## Install

1. Download `Sizer.dmg` from the [latest release](../../releases/latest).
2. Open it and drag **Sizer** to Applications, then open it from Applications.
3. Sizer is **not notarized by Apple**, so macOS blocks the first launch. Go to **System Settings → Privacy & Security** and click **Open Anyway**.
4. Allow Sizer in **System Settings → Privacy & Security → Accessibility**.
5. If SizeUp is running, Sizer offers to quit it, because two apps can't hold the same shortcuts. Also remove SizeUp from **System Settings → General → Login Items**.

Sizer adds itself to Login Items on first launch; turn that off in Preferences if you prefer.

## Limitations

- **Space Above / Below do nothing.** Spaces have been a single row since OS X Lion, so there is no Space above or below. The shortcuts are kept for parity with SizeUp.
- **Next/Previous Space** works like SizeUp's did: Sizer briefly holds the window by its title bar and presses Mission Control's *Move left/right a space* shortcut. Those two shortcuts must stay on in System Settings → Keyboard → Keyboard Shortcuts → Mission Control. If you are still holding the shortcut's modifier keys, Sizer shows *Release Keys* and waits for you to let go.
- **Not yet tested:** moving windows between monitors and between Spaces on real hardware (the development Mac has one display and one Space). The placement math for monitors is covered by tests.
- Windows in macOS full-screen mode are left alone.

## Build from source

Needs Xcode or the Command Line Tools (Swift 5.9 or later).

```sh
./build.sh            # build/Sizer.app, universal
./build.sh install    # also copies to /Applications and relaunches
./build.sh dist       # dist/<version>/Sizer.dmg, Sizer.zip and SHA256SUMS
./tests/run.sh        # placement math checks
```

`build.sh` signs with `$SIZER_SIGN_IDENTITY`, or a self-signed code-signing identity named **Sizer Local Signing** in your keychain, or ad hoc. A fixed identity keeps the Accessibility permission across rebuilds; with ad-hoc signing you grant it again after every install. To make your own identity, create a self-signed certificate with Keychain Access → Certificate Assistant → Create a Certificate (type *Code Signing*).

Release builds are signed with the developer's own *Sizer Local Signing* certificate, so Accessibility carries over when you update from one release to the next.

Shortcut status for troubleshooting: `defaults read local.Sizer LastRegistration` shows how many shortcuts were registered and which are taken by another app.

## License

MIT. See [LICENSE](LICENSE). SizeUp is a trademark of Irradiated Software; Sizer is an independent project and is not affiliated with it.
