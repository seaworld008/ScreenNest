#!/bin/zsh
# Build a universal local app. Developer ID signing is opt-in.
set -euo pipefail
cd "$(dirname "$0")"
source packaging/product.zsh
VERSION="${1:-1.0.0}"
if [[ ! "$VERSION" =~ '^[0-9]+[.][0-9]+[.][0-9]+$' ]]; then
    echo "Expected a numeric version such as 1.0.0" >&2
    exit 2
fi

mkdir -p build
stage=$(mktemp -d "build/.$PRODUCT.XXXXXXXX")
trap 'rm -R "$stage"' EXIT
bundle="$stage/$DISPLAY_NAME.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp -R Resources/*.lproj Resources/AppIcon.icns LICENSE NOTICE "$bundle/Contents/Resources/"

for arch in arm64 x86_64; do
    swiftc -O -module-name "$PRODUCT" -target "$arch-apple-macos13" -o "$stage/$PRODUCT-$arch" Sources/*.swift
done
lipo -create "$stage/$PRODUCT-arm64" "$stage/$PRODUCT-x86_64" -output "$bundle/Contents/MacOS/$PRODUCT"

cat > "$bundle/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$DISPLAY_NAME</string>
    <key>CFBundleDisplayName</key><string>$DISPLAY_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$PRODUCT</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>tr</string><string>zh-Hans</string></array>
    <key>NSHumanReadableCopyright</key><string>© 2026 seaworld008 · GPL-3.0-only</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
EOF

SIGN_IDENTITY="${SIGN_IDENTITY:--}"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --sign - "$bundle"
else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$bundle"
fi
codesign --verify --strict --all-architectures "$bundle"
if [[ -e "$APP" || -L "$APP" ]]; then
    if [[ -L "$APP" || "$(plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist")" != "$BUNDLE_ID" ]]; then
        echo "Refusing to replace an unrelated app at $APP" >&2
        exit 1
    fi
    mv "$APP" "$stage/previous.app"
fi
if ! mv "$bundle" "$APP"; then
    if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$APP"; fi
    exit 1
fi
echo "Built $APP ($VERSION)"
