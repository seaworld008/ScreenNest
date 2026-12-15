<p align="center">
  <img src="docs/assets/icon.png" width="112" height="112" alt="">
</p>

<h1 align="center">屏栖 · ScreenNest</h1>

<p align="center">
  Disconnect and restore individual external displays from the Mac menu bar.
</p>

<p align="center">
  <a href="build.sh"><img src="docs/assets/macos.svg" alt="macOS deployment target 13+"></a>
  <a href="scripts/check-bundle.sh"><img src="docs/assets/architectures.svg" alt="Build targets arm64 and x86_64"></a>
  <a href="LICENSE"><img src="docs/assets/license.svg" alt="License GPL-3.0-only"></a>
</p>

When you want to work on just one screen, turn off an external monitor in ScreenNest. macOS removes it from the desktop, so windows can move to the remaining screens. Flip the same switch to bring it back without touching the cable. Whether the monitor enters standby depends on its firmware.

ScreenNest also adjusts hardware brightness and previews display modes. The interface is available in English, Simplified Chinese and Turkish.

## Build and run

You need a Mac with macOS 13 or later, a recent Swift compiler and the macOS SDK from Xcode or the Command Line Tools. There are no third-party runtime dependencies. Run these commands from the source directory.

```sh
./test.sh
./build.sh
./scripts/check-bundle.sh
```

The build creates **`build/屏栖 · ScreenNest.app`** with an ad hoc signature. It leaves installed applications in place. The badges above describe the deployment target, build architectures and license. Each links to the corresponding source or check.

Before opening ScreenNest, quit any other utility that manages the same displays. Leave a working display available and note the original brightness and mode of each screen.

```sh
open "build/屏栖 · ScreenNest.app"
```

Click the display icon in the menu bar. To start the app automatically in future sessions, choose **Settings → Launch at login**. This is optional.

## Using ScreenNest

| Task | Menu action |
| --- | --- |
| Work on fewer screens | Turn off the external display you want to disconnect. Wait for verification before making another change. |
| Tell similar screens apart | With multiple external screens, choose **Identify displays** to show the corresponding numbers on active screens. |
| Bring screens back | Turn a screen on individually or use **Restore all external displays** to reconnect them in sequence. |
| Adjust brightness | Move a screen’s slider. ScreenNest saves the level after reading it back from the device. |
| Try another display mode | Select **Resolution** or **Refresh rate** under an active external display. Choose **Keep** within 15 seconds or ScreenNest attempts to restore the previous mode. |

The built-in panel has a brightness slider and no disconnect switch. ScreenNest checks for another usable screen before disabling an output. If macOS cannot confirm a change, reopen the menu to see the current state. For a monitor that does not return, check the cable or reconnect it physically while keeping the working screen available.

**Can't find the menu bar icon after disconnecting a screen?** If macOS runs out of menu bar space, look for a small **ScreenNest ▾** button near the top right of the remaining desktop. It opens the same menu, including each display's own switch. It disappears when the regular icon is accessible again or the displays are back. You can dismiss it with **×**. If neither entrance is available, open the running app again from Finder and choose **Restore all external displays** in the dialog.

### Brightness and persistence

Drag the brightness slider to preview the percentage above the thumb and at the right edge. You can pause or reverse direction while holding the mouse down. Release to apply the final percentage. ScreenNest reads it back before saving it.

- ScreenNest restores saved levels at launch, on wake and when a display reconnects. Some monitors reset their brightness when switching refresh rates. Before previewing a mode, ScreenNest checks that the affected monitor's brightness still matches its saved level. Only then does it recheck that monitor during the preview and after confirmation or rollback. A newer slider change, explicit save or forget takes precedence. Without a saved level, ScreenNest leaves brightness to the display. macOS automatic brightness can still respond to ambient light.
- To save an adjustment made with the keyboard or monitor buttons, choose **Brightness settings → Remember current brightness**. Use **Forget saved brightness** to stop restoring that screen’s level.
- **Save to monitor hardware** is off by default. Enabling it allows manual changes and explicit saves to request a DDC Save Current Settings operation. Some monitors also save unrelated settings. Whether values survive a power loss depends on the device.
- Quitting leaves hardware brightness in place. Disconnects and confirmed mode changes apply to the current login session. Restore the desired screens and modes before quitting if you want the original layout back.

### Moving from Unplug

ScreenNest uses its own application identifier, `com.seaworld008.ScreenNest`. It does not automatically read or modify the old preferences. **Settings → Import brightness from Unplug…** lets you explicitly copy missing brightness values from an earlier compatible build. The original 1.0.0 release had no saved brightness records.

Import leaves existing ScreenNest values, hardware-save permissions, login items and display routing untouched. Imported values take effect at the next launch, wake or reconnection. When identical monitors have no distinct serial numbers, preferences can follow the port. Check the screen numbers after swapping cables.

## Compatibility

ScreenNest uses Swift, AppKit, CoreGraphics and IOKit. Software disconnection and several hardware control paths depend on private macOS interfaces that can change between releases. External brightness requires either a supported native control or a compatible DDC/CI connection. Docks and adapters may block commands. If the app cannot match a control channel to a specific screen, hardware brightness may be unavailable.

Resolution choices come from the desktop modes macOS exposes, including available HiDPI variants. ScreenNest prefers the current refresh rate when switching resolution. The menu shows a different rate if a change is necessary. It does not create custom modes or virtual displays.

## Verification

| Command | What it checks |
| --- | --- |
| `./test.sh` | Simulated display changes, routing, brightness persistence, preference import and mode rollback. Uses in-memory preferences and fake devices. |
| `./scripts/check-bundle.sh` | Built app metadata, executable slices, deployment targets, localizations, icon, license and signature. Does not launch the app. |
| `./scripts/package-local.sh` | Packages the current ad hoc build, runs offline tests from its source ZIP, rebuilds the app and verifies the ZIP and read-only DMG. Requires Python 3.9+ and the standard macOS disk image tools. |
| `./test.sh --probe` | Optional live checks that read connected screens, hardware brightness and available modes. Menu interactions use simulated brightness devices. |

A successful build or simulation cannot confirm hardware behavior. Verify disconnection, brightness writes, wake and mode recovery on the intended Mac, cable and monitor before relying on them. See [distribution notes](RELEASING.md) for signing, packaging and corresponding source. Local packages in `build/local/` can fail Gatekeeper assessment. They are intended for local testing only.

## Origin and license

ScreenNest is based on [Unplug](https://github.com/iltekin/unplug) by Sezer Iltekin. See [NOTICE](NOTICE) for attribution.

ScreenNest © 2026 seaworld008. Licensed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`), without warranty.
