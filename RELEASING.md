# 屏栖 · ScreenNest distribution

The application bundle is `屏栖 · ScreenNest.app`, the executable and Swift module are `ScreenNest`, and the identifier is `com.seaworld008.ScreenNest`. See [packaging/product.zsh](packaging/product.zsh). Version numbers embedded in a local build do not imply a public release.

## Local verification

Run the following commands from the repository root. They do not open the app or operate a display.

```sh
./test.sh
SIGN_IDENTITY=- ./build.sh 1.0.3
./scripts/check-bundle.sh
./scripts/package-local.sh
(cd build/local && shasum -a 256 -c SHA256SUMS)
```

Before distribution, verify behavior on the hardware you intend to support. Include the macOS version, device and connection type in the test record. Keep the [GPL-3.0-only license](LICENSE) and [upstream notice](NOTICE) with the corresponding source and each app bundle.

### Reproducible local packaging

The local packaging script uses Python 3.9+ (standard library), ditto and hdiutil. It does not read release credentials or submit software to Apple. It requires an ad hoc build and places the following artifacts in `build/local/`.

- `ScreenNest-<version>-macos-universal-local.dmg` contains the application and a link to Applications. The script mounts the image read-only in a private temporary directory, compares the app with the input and detaches the image.
- `ScreenNest-<version>-macos-universal-local.zip` contains just the app. The system extractor must preserve the executable and signatures.
- `ScreenNest-<version>-source.zip` includes the source, resources, tests, build and packaging scripts, license and notices from the working tree. Review the allowlist in `scripts/archive.py` when adding build inputs.
- `SHA256SUMS` covers the DMG, app ZIP and corresponding source ZIP. The checks log stays local. A completed local packaging run does **not** mean Gatekeeper accepted the binaries.

The script rebuilds from the extracted source on this host and compares both ZIPs byte for byte. File ordering, ZIP timestamps and permission bits are normalized. Reproducibility across SDKs, compiler versions and signing identities is not assumed. Disk images contain filesystem metadata that can vary per run. Verify their contents and use the checksum for each individual image.

Do not upload local test archives as production releases. Check the final signed and notarized package independently on a clean Mac after a real download.

## Two local acceptance passes before pushing

Keep the candidate local until the owner has reviewed it and both passes below have passed. Record the package hash, executable hash, installed path, starting display layout, results and restoration evidence for each pass. Use the same candidate for both. If the app changes, repeat both passes with the replacement build.

1. Install the candidate from its package into an unoccupied application path, launch the installed copy and verify the process path and bundle ID. Keep a working screen available throughout. Run the entire checklist below, restore the original setup, quit, and uninstall only that verified copy. Check that the app and process are gone. Preserve user preferences and unrelated applications.
2. Recheck the package checksum. Install it again, launch it and repeat every functional check, including persistence after reinstallation. Restore all test changes and report the final installation state.

| Functional check | Required evidence for each pass |
| --- | --- |
| Launch and menu | One process from the installed bundle, expected language, correct display list, About, license, settings and quit |
| Display safety | Independent disconnect and reconnect, correct screen identity, last-screen protection, no built-in switch, no duplicate rows |
| Multiple monitors | Identify, switch each independently, then restore all without changing another device by mistake |
| Hardware brightness | Verify writes by reading back each device, remember and forget, reconnect, restart, wake, and check independent values |
| Display modes | Resolution, HiDPI when available, refresh rate, Keep, manual revert and 15-second automatic rollback |
| Preferences | Check that existing ScreenNest brightness values survive an update. Verify login behavior and optional monitor saves only within explicitly authorized test settings |
| Recovery | Record initial and final layout, modes, brightness, settings, app paths and cleanup |

Record blocked or untested checks separately. They do not count as passes. Keep the current security policy intact. Resolve distribution failures before public release. Once acceptance and publication are authorized, push the topic branch to the independent repository, open a PR, verify checks, merge into `main` and build release artifacts from the verified merge commit. Recheck that the reviewed sources match what is being shipped.

## Preparing a distribution archive

Only run `./release.sh <version>` when a signed distribution build and a submission to Apple are intended. The script requires your own Developer ID Application identity in `SIGN_IDENTITY` and a configured notarytool keychain profile in `NOTARY_PROFILE`. Supply them through the environment or a private, untracked `.release.env` file. Never commit credentials.

The script signs and verifies the universal app, submits an archive to Apple, staples and validates the ticket, runs a Gatekeeper assessment and produces `build/ScreenNest-<version>.zip` and `build/ScreenNest-<version>-source.zip`. Check both SHA-256 values and validate a fresh extraction before publication. Make the complete corresponding source available alongside the binary at the same download location.

## Publishing separately

The intended independent repository is `seaworld008/ScreenNest`. Verify ownership, the destination remote and exact revision before any publication. Do not publish ScreenNest artifacts to the upstream project. The release script does not create a repository, tag, GitHub release or tap.

The generated `packaging/screennest.rb` is a draft cask. Its URL assumes a future release tagged `v<version>` with the matching archive name. Confirm that the actual URL works and the downloaded hash matches before distributing the cask. Do not advertise downloads, a Homebrew install command or notarization until independently verified.

## Website and roadmap

GitHub Pages serves the static `docs/` directory from `main` at [seaworld008.github.io/ScreenNest](https://seaworld008.github.io/ScreenNest/). Use `?lang=en` for English. The browser demo only changes the illustration. The [English](ROADMAP.en.md) and [Chinese](ROADMAP.md) roadmaps describe proposals.

Before a version change, check the default version in `build.sh`, the local build example above and the versioned release URLs in `docs/index.html`. Use the actual asset names and update the signing notice for that build. Include new site assets in the source archive allowlist. Verify both languages, the switch, the brightness preview and the public download URLs. Compare the extracted source archive against the tagged tree. Keep the local checks report out of the public assets.
