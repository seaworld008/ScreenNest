#!/bin/zsh
# SPDX-License-Identifier: GPL-3.0-only
# Package an existing ad hoc build. Never source release credentials, run an
# installer, launch the app, contact the notary service or change system policy.
set -euo pipefail
cd "$(dirname "$0")/.."
source packaging/product.zsh
umask 022

./scripts/check-bundle.sh
codesign -dv "$APP" 2>&1 | grep -Fx 'Signature=adhoc' || {
    echo "Local packaging requires an ad hoc build. Use the separate distribution workflow for Developer ID." >&2
    exit 1
}
version=$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")
[[ "$version" =~ '^[0-9]+[.][0-9]+[.][0-9]+$' ]] || exit 2
base="$PRODUCT-$version-macos-universal-local"
out="$PWD/build/local"
# Some macOS volumes permit writes but prohibit mounting another filesystem
# beneath them. Always do the private, read-only mount in the system temp area.
work=$(mktemp -d "${TMPDIR:-/tmp}/ScreenNest.package.XXXXXXXX")
work=$(cd "$work" && pwd -P)
mountpoint="$work/mounted"
mounted=0
cleanup() {
    if (( mounted )); then
        hdiutil detach "$mountpoint" -quiet || { echo "Check mounted image at $mountpoint" >&2; return 1; }
    fi
    rm -R "$work"
}
trap cleanup EXIT
mkdir -p "$work"/{artifacts,source,payload} "$mountpoint"
files="$work/artifacts"
zip="$files/$base.zip"
dmg="$files/$base.dmg"
src="$files/$PRODUCT-$version-source.zip"
checks="$files/$base-checks.txt"

# Keep signing configuration, .git, legacy bundles and local reports out of the source.
python3 scripts/archive.py --source-version "$version" "$src"
ditto -x -k "$src" "$work/source"
tree="$work/source/$PRODUCT-$version"
(
    cd "$tree"
    ./test.sh | tee "$work/tests.txt"
    SIGN_IDENTITY=- ./build.sh "$version"
    ./scripts/check-bundle.sh
    python3 scripts/archive.py --source-version "$version" "$work/second-source.zip"
    python3 scripts/archive.py --local-app "$APP" "$work/second-app.zip"
)
cmp "$src" "$work/second-source.zip"
diff -qr "$APP" "$tree/$APP"
python3 scripts/archive.py --local-app "$APP" "$zip"
cmp "$zip" "$work/second-app.zip"

# Use the system's archive extractor, then inspect the actual unpacked bundle.
ditto -x -k "$zip" "$work/payload"
extracted="$work/payload/$DISPLAY_NAME.app"
./scripts/check-bundle.sh "$extracted"
diff -qr "$APP" "$extracted"
ln -s /Applications "$work/payload/Applications"
hdiutil create -nospotlight -fs HFS+ -volname "$DISPLAY_NAME" -format UDZO \
    -srcfolder "$work/payload" "$dmg"
hdiutil verify "$dmg"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$mountpoint" "$dmg"
mounted=1
[[ "$(readlink "$mountpoint/Applications")" == "/Applications" ]]
./scripts/check-bundle.sh "$mountpoint/$DISPLAY_NAME.app"
diff -qr "$APP" "$mountpoint/$DISPLAY_NAME.app"
hdiutil detach "$mountpoint" -quiet
mounted=0

# Rejection or unavailability is a recorded distribution result, not a
# reason to discard a structurally valid local test build.
assessment() {
    local label="$1" rc=0
    shift
    echo "== $label =="
    "$@" 2>&1 || rc=$?
    echo "exit=$rc"
}
(
    cd "$work"
    app="payload/$DISPLAY_NAME.app"
    image="artifacts/$base.dmg"
    echo "ScreenNest $version · local test package only · GPL-3.0-only"
    cat tests.txt
    echo "Rebuilt from extracted source, identical source and app ZIPs: PASS"
    echo "App bundle, ZIP extraction, read-only DMG mount, Applications link and byte comparison: PASS"
    echo "Code signature integrity and embedded LICENSE and NOTICE: PASS"
    echo "Not submitted for notarization. See the assessment exit codes below."
    sw_vers
    uname -m
    swiftc --version
    xcrun --sdk macosx --show-sdk-version
    python3 --version
    lipo -archs "$app/Contents/MacOS/$PRODUCT"
    for arch in arm64 x86_64; do
        otool -arch "$arch" -l "$app/Contents/MacOS/$PRODUCT" | awk -v arch="$arch" '$1 == "minos" {print arch, "deployment target", $2}'
    done
    shasum -a 256 "$app/Contents/MacOS/$PRODUCT"
    codesign -dv --verbose=2 "$app" 2>&1
    assessment "Gatekeeper status" spctl --status
    assessment "App execution assessment" spctl --assess --type execute --verbose=4 "$app"
    if command -v syspolicy_check >/dev/null; then
        assessment "App distribution assessment" syspolicy_check distribution "$app"
    else
        echo "syspolicy_check unavailable"
    fi
    assessment "App attached ticket" xcrun stapler validate "$app"
    assessment "DMG signature" codesign --verify --verbose=2 "$image"
    assessment "DMG attached ticket" xcrun stapler validate "$image"
    assessment "DMG opening assessment" spctl --assess --type open --context context:primary-signature --verbose=4 "$image"
) | python3 -c 'import sys; sys.stdout.write(sys.stdin.read().replace(sys.argv[1] + "/", ""))' "$work" | tee "$checks"
(
    cd "$files"
    shasum -a 256 "$base.dmg" "$base.zip" "$PRODUCT-$version-source.zip" "$base-checks.txt" > SHA256SUMS
    shasum -a 256 -c SHA256SUMS
)
mkdir -p "$out"
for artifact in "$files"/*; do
    mv "$artifact" "$out/"
done
echo "Local artifacts: $out"
