<p align="center">
  <img src="docs/assets/icon.png" width="96" height="96" alt="">
</p>

<h1 align="center">屏栖 · ScreenNest</h1>

<p align="center">
  <a href="README.md">简体中文</a> · <strong>English</strong>
</p>

<p align="center">Disconnect and restore individual external displays from the Mac menu bar, without reaching for a cable.</p>

<p align="center">
  <a href="build.sh"><img src="docs/assets/macos.svg" alt="macOS deployment target 13+"></a>
  <a href="scripts/check-bundle.sh"><img src="docs/assets/architectures.svg" alt="Build targets arm64 and x86_64"></a>
  <a href="LICENSE"><img src="docs/assets/license.svg" alt="License GPL-3.0-only"></a>
</p>

<p align="center">
  <a href="https://seaworld008.github.io/ScreenNest/?lang=en">Website and demo</a> ·
  <a href="ROADMAP.en.md">Roadmap</a> ·
  <a href="https://github.com/seaworld008/ScreenNest/releases/latest"><strong>Download the latest release</strong></a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="https://github.com/seaworld008/ScreenNest/issues">Report an issue</a>
</p>

Want to work on just one screen? Switch off the external monitor you don't need. macOS removes it from the desktop so windows can move to your remaining screens. Flip the same switch to bring it back. Whether the monitor enters standby depends on its firmware.

<p align="center">
  <a href="docs/assets/readme/displays-en.jpg"><img src="docs/assets/readme/displays-en.jpg" width="360" alt="Light menu with the desk display on and a second portrait display disconnected, each with its own switch"></a>
  <a href="docs/assets/readme/brightness-en.jpg"><img src="docs/assets/readme/brightness-en.jpg" width="360" alt="Dark menu showing a 72% brightness preview above the external display slider and a Release to apply prompt"></a>
</p>
<p align="center"><sub>Independent display switches and a live brightness preview. Screenshots use sample display names and levels. Click to enlarge.</sub></p>

## Download and install

> [!IMPORTANT]
> The current build is ad hoc signed and has not been notarized by Apple. Local Gatekeeper assessments rejected both the app and the DMG. macOS may block a downloaded copy. Keep system security protections enabled. You can also [build from source](#build-from-source).

1. Choose the **DMG** or **app ZIP** from [Releases](https://github.com/seaworld008/ScreenNest/releases/latest). Both contain the same universal app. The ZIP with `source` in its name contains the source code.
2. Open the disk image or extract the app ZIP. Drag `屏栖 · ScreenNest.app` to Applications. Before the first launch, quit other utilities that manage the same displays and keep a working screen available.
3. Open ScreenNest and click the display icon in the menu bar. To start it automatically when you sign in, choose **Settings → Launch at login**.

ScreenNest targets macOS 13 or later and includes English, Simplified Chinese and Turkish. It uses Swift and AppKit and has no third-party runtime dependencies.

## Disconnect and restore displays

| Task | What to do |
| --- | --- |
| Disconnect one display | Turn off the switch beside its name and wait for confirmation. The built-in display has no off switch. ScreenNest checks for another usable screen before disconnecting an output. |
| Tell similar displays apart | With multiple external displays connected, choose **Identify displays**. Match the numbers in the menu to those briefly shown on the active screens. |
| Bring screens back | Turn on the individual switch or choose **Restore all external displays** to reconnect them in sequence. |

**Can't find the menu bar icon?** If macOS runs out of menu bar space, look for **ScreenNest ▾** near the top right of the remaining desktop. This floating button opens the same menu. If neither is visible, open the running app again from Finder and confirm **Restore all external displays**. If a monitor still shows no picture, keep a working screen available while checking or reconnecting the cable.

Disconnects and confirmed mode changes apply to the current login session. Quitting the app doesn't undo them. To return to your previous layout, reconnect the screens and select the original modes before quitting.

## Brightness and saved levels

- **Drag to preview, release to apply.** The percentage follows the slider thumb and updates at the right edge. You can pause or reverse direction without changing the hardware level. On release, ScreenNest applies the final value and reads it back before saving it for that screen.
- **Keep a level set elsewhere.** After using the keyboard or monitor buttons, choose **Brightness settings → Remember current brightness**. Choose **Forget saved brightness** to stop automatic restoration for that screen.
- **Automatic restoration.** ScreenNest restores saved levels at launch, on wake and when a display reconnects. During a mode change, it rechecks only the affected monitor and only if its brightness still matched the saved level before the change. New manual adjustments take precedence. macOS automatic brightness can still respond to ambient light.

<details>
<summary>Brightness unavailable or saved on the wrong monitor?</summary>

An external display needs a supported native brightness control or a working DDC/CI connection. Check the monitor's DDC/CI setting, cable and adapter. Some docks block control commands. ScreenNest may disable brightness when it cannot reliably identify a control channel.

When serial numbers are missing or duplicated, preferences can follow the port. Check the display numbers after swapping cables.

**Save to monitor hardware** is off by default. When enabled, a manual adjustment or explicit save can request that the monitor store its current settings. Some monitors save other settings too. Whether values survive power loss depends on the firmware.

</details>

## Resolution and refresh rate

Select **Resolution** or **Refresh rate** under an active external display. ScreenNest lists the desktop modes macOS provides, including available HiDPI options. When switching resolution, it prefers the current refresh rate. If a different rate is needed, the menu shows it beside the resolution.

<p align="center">
  <a href="docs/assets/readme/refresh-en.jpg"><img src="docs/assets/readme/refresh-en.jpg" width="440" alt="Refresh rate menu with 144 Hz selected for a 2560 × 1440 display and alternatives of 120 Hz and 60 Hz"></a>
</p>

Choose **Keep** within **15 seconds**. If the picture looks wrong, revert immediately or let the countdown expire so ScreenNest can attempt to restore the previous mode. Available combinations depend on the Mac, display and connection. ScreenNest does not create custom resolutions or virtual displays.

## Build from source

Use a recent Swift compiler and the macOS SDK from Xcode or the Xcode Command Line Tools.

```sh
git clone https://github.com/seaworld008/ScreenNest.git
cd ScreenNest
./test.sh
./build.sh
./scripts/check-bundle.sh
open "build/屏栖 · ScreenNest.app"
```

The default build creates an ad hoc signed universal app and leaves installed copies in place. Quit any other running instance of ScreenNest before opening the new build.

<details>
<summary>Tests, packaging and compatibility</summary>

| Command | What it checks |
| --- | --- |
| `./test.sh` | Display routing, brightness persistence, slider tracking and mode rollback with simulated devices and in-memory preferences. |
| `./scripts/check-bundle.sh` | App identity, architectures, deployment targets, localizations, icon, license and signature. Does not launch the app. |
| `./test.sh --probe` | Optional read-only checks of connected screens, hardware brightness and display modes. Menu interactions use simulated brightness devices. |
| `./scripts/package-local.sh` | Creates ZIP, DMG and corresponding source archives from a local ad hoc build, then rebuilds from source for comparison. Requires Python 3.9 or later. |

Some features depend on private macOS interfaces that may change between OS versions. The universal binary targets Apple silicon and Intel. Verify hardware behavior on your intended setup. See [distribution and verification notes](RELEASING.md).

</details>

## License and credits

ScreenNest is based on [Unplug](https://github.com/iltekin/unplug) by Sezer Iltekin. See [NOTICE](NOTICE) for attribution.

ScreenNest © 2026 seaworld008. Distributed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`), without warranty.
