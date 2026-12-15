#!/bin/zsh
# Inspect the compiled bundle on disk without opening the app or querying a display.
set -euo pipefail
cd "$(dirname "$0")/.."
source packaging/product.zsh
bundle="${1:-$APP}"
plist="$bundle/Contents/Info.plist"
resources="$bundle/Contents/Resources"
binary="$bundle/Contents/MacOS/$PRODUCT"

check_field() {
    local actual
    actual=$(plutil -extract "$1" raw "$plist")
    [[ "$actual" == "$2" ]] || { echo "Incorrect $1: $actual" >&2; exit 1; }
}

plutil -lint "$plist"
check_field CFBundleName "$DISPLAY_NAME"
check_field CFBundleDisplayName "$DISPLAY_NAME"
check_field CFBundleExecutable "$PRODUCT"
check_field CFBundleIdentifier "$BUNDLE_ID"
check_field LSMinimumSystemVersion 13.0
check_field LSUIElement true
[[ -x "$binary" ]]
for arch in arm64 x86_64; do
    lipo "$binary" -verify_arch "$arch"
    minos=$(otool -arch "$arch" -l "$binary" | awk '$1 == "minos" {print $2}')
    [[ "$minos" == 13.0 ]] || { echo "Unexpected deployment target $minos for $arch" >&2; exit 1; }
    echo "$arch · macOS $minos"
done
for locale in en tr zh-Hans; do
    strings="$locale.lproj/Localizable.strings"
    plutil -lint "$resources/$strings"
    cmp "Resources/$strings" "$resources/$strings"
    case "$locale" in
        en)      about_label="About"; quit_label="Quit" ;;
        tr)      about_label="Hakkında"; quit_label="Çıkış" ;;
        zh-Hans) about_label="关于"; quit_label="退出" ;;
    esac
    [[ "$(plutil -extract About raw "$resources/$strings")" == "$about_label" ]]
    [[ "$(plutil -extract Quit raw "$resources/$strings")" == "$quit_label" ]]
done
cmp Resources/AppIcon.icns "$resources/AppIcon.icns"
cmp LICENSE "$resources/LICENSE"
cmp NOTICE "$resources/NOTICE"
cmp LICENSE docs/LICENSE.txt
grep -Fq 'Version 3, 29 June 2007' LICENSE
grep -Fxq 'SPDX-License-Identifier: GPL-3.0-only' NOTICE
codesign --verify --strict --all-architectures --verbose=2 "$bundle"
codesign -dv "$bundle" 2>&1 | grep -Fx "Identifier=$BUNDLE_ID"
echo "$DISPLAY_NAME bundle checks passed"
