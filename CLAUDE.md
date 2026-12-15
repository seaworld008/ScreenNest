# 屏栖 · ScreenNest

This macOS menu bar app uses Swift and AppKit. The build uses `swiftc` directly. There is no Xcode project. Keep product names and paths consistent with `packaging/product.zsh` and `Sources/ScreenNest.swift`. Quote the application path because it contains spaces.

- Run `./test.sh`, `./build.sh` and `./scripts/check-bundle.sh` for offline checks. The optional `--probe` test queries real hardware.
- Keep the built-in display out of the disconnect controls and recheck the remaining usable screens before an external disconnect.
- Read activity from CoreGraphics. Stored preferences are for brightness and routing hints only.
- Keep legacy imports user-initiated and read-only on the source domain. Do not import hardware-write consent.
- Regenerate the app and site icons with `swift scripts/make-icon.swift`. Use original vector artwork for the app icon.
- Keep the GPL-3.0-only license and attribution in `NOTICE` with source and binary packages.
- Follow [RELEASING.md](RELEASING.md) for explicitly requested distribution work.
