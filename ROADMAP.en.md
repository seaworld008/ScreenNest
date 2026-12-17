# ScreenNest roadmap

[简体中文](ROADMAP.md) · English · [Current features](README.en.md) · [Releases](https://github.com/seaworld008/ScreenNest/releases)

The goal is to plug in a tablet, find it in the Mac menu bar, choose **Extend**, and drag a window onto it. When you disconnect, your other displays should stay put.

The 1.0 series manages displays macOS already knows about. It switches external displays, adjusts hardware brightness and previews resolutions and refresh rates. **Tablet connections, virtual displays, layout and mirroring controls are proposals.** The versions below suggest an order of work. They carry no release dates, compatibility guarantees or measured performance claims.

## What can the device receive?

| Device | Proposed connection | First use |
| --- | --- | --- |
| Sidecar-compatible iPad | Apple Sidecar over a cable or wirelessly | Both devices need the same Apple Account with two-factor authentication. USB requires a data cable and trust on the iPad. Wireless use has additional Continuity requirements. |
| USB-C monitor, portable display or tablet with DP-in | Physical display detected by macOS | Both the cable and the input must carry video. A tablet with DP-out alone cannot receive a video signal through that port. |
| Android tablet without a video input | A separate Mac desktop and a tablet receiver | Pair and authorize the receiver. Start with a local network and evaluate USB per device. |

## Proposed milestones

### v1.1 · Sidecar and desktop modes

- Distinguish detection, availability, connection in progress, extension, mirroring and conditions that need attention. USB discovery triggers a refresh. macOS determines Sidecar availability. Merge wired and wireless entries for the same iPad.
- Verify reconnection and disconnection after initial setup in macOS. Prefer a cable, offer wireless, and report the transport only when confirmed.
- Attempt direct connection only on validated systems. We have found no stable public API for starting Sidecar. Isolate private interfaces and fall back to Displays settings with instructions. Keep all trust decisions with the user.
- Offer extension and mirroring on supported displays, identify the mirror source and provide a way back. Check the resulting desktop arrangement with macOS. Refresh on denial, timeout or removal.
- **Acceptance** requires a built-in display, monitor and iPad working together. Test moving windows independently, undoing mirroring, a locked or untrusted iPad, repeated clicks, disconnection and unavailable interfaces.

### v1.2 · Layout memory and reconnection

- Start with left, right, above and below. Evaluate precise alignment later. Match layouts by reliable identity and display combination. Ask when screens are missing or ambiguous.
- Automatic extension is opt-in per device. Bound retries and respect manual disconnection. Check for an active wireless session before reacting to cable removal.
- **Acceptance** covers hot-plugging, restarts, sleep, changed ports, identical monitors, dock removal and a crowded menu bar. Snapshot the layout before changing it. Recover a usable layout without overwriting newer choices.

### v1.3 · Android over a local network

- Validate creation, identification and disposal of an independent virtual display. ScreenCaptureKit captures content. Virtual display creation needs separate API and compatibility testing.
- With screen recording permission, capture only the selected virtual screen. Evaluate VideoToolbox encoding and Android MediaCodec decoding. Start with view-only access, local pairing, authenticated peers and encrypted transport.
- **Acceptance** requires distinct windows on the Mac and tablet. On permission denial, receiver exit or network loss, stop capture and clean up. Never fall back to sharing the main screen. Measure latency, frame rate, power use and reconnection time.

### v1.4 · Android over USB and optional input

- Evaluate Android Open Accessory and other USB data paths by device. Test accessory support, authorization and reconnection. Aim to avoid debugging mode and third-party drivers. Explain unsupported connections and offer the local network option.
- Assess touch, pen and pointer input separately. Keep input disabled by default, require explicit revocable permission and scope it to the paired session.
- **Acceptance** covers charge-only cables, denied permission, multiple vendors, offline use, rotation, scaling, disconnects and reconnects. Verify coordinate mapping and termination of input access.

## Release criteria throughout

1. Keep a usable display available. Never offer a built-in disconnect switch. A failed tablet session must leave physical screens and recovery controls intact.
2. Manage Sidecar, physical outputs and virtual sessions separately. Enable brightness only on reliably matched hardware to avoid misdirected DDC/CI writes.
3. Report simulations, system state, visual observations and hardware readback separately. Record models, OS, cable, transport and untested combinations. Restore the original setup and limit support claims to verified devices.

## Research

- [Apple Sidecar requirements](https://support.apple.com/en-us/102597) · [Extend or mirror a Mac desktop](https://support.apple.com/guide/mac-help/mchlb5f905a1/mac)
- [BetterDisplay first connection](https://betterdisplay.pro/guide/technical-reference/sidecar/) · [sidecarctl private API experiments](https://github.com/tsilenzio/sidecarctl)
- [Lenovo Tab Extreme DP-in and DP-out](https://support.lenovo.com/us/en/solutions/ht515162-lenovo-tab-extreme-frequently-asked-questions-faqs) · [Duet wired connections](https://www.duetdisplay.com/help-center/how-to-connect-your-ipad-iphone-or-android-with-a-usb-cable)
- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) · [VideoToolbox](https://developer.apple.com/documentation/videotoolbox) · [MediaCodec](https://developer.android.com/reference/android/media/MediaCodec) · [Android Open Accessory](https://source.android.com/docs/core/interaction/accessories/protocol)

Third-party projects are references only. ScreenNest does not require them. Share your device and use case in [GitHub Issues](https://github.com/seaworld008/ScreenNest/issues). Omit serial numbers and account details.
