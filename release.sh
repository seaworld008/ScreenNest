#!/bin/zsh
# Explicit distribution step. This submits a signed archive to Apple.
set -euo pipefail
cd "$(dirname "$0")"
source packaging/product.zsh
VERSION="${1:?Usage: ./release.sh <version>}"
if [[ -f .release.env ]]; then source .release.env; fi
: "${SIGN_IDENTITY:?Set your own Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set your own notarytool keychain profile}"
[[ "$SIGN_IDENTITY" != "-" ]] || { echo "Distribution requires a Developer ID" >&2; exit 2; }
export SIGN_IDENTITY
./build.sh "$VERSION"
./scripts/check-bundle.sh

ZIP="build/$PRODUCT-$VERSION.zip"
submission=$(mktemp -d "build/.notary.XXXXXXXX")
trap 'rm -R "$submission"' EXIT
python3 scripts/archive.py --source-version "$VERSION" "$submission/source.zip"
ditto -c -k --keepParent "$APP" "$submission/upload.zip"
xcrun notarytool submit "$submission/upload.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose "$APP"
ditto -c -k --keepParent "$APP" "$submission/final.zip"
mv "$submission/final.zip" "$ZIP"
SOURCE_ZIP="build/$PRODUCT-$VERSION-source.zip"
mv "$submission/source.zip" "$SOURCE_ZIP"
SHA=$(shasum -a 256 "$ZIP" | awk '{print $1}')
sed -e "s/__VERSION__/$VERSION/" -e "s/__SHA256__/$SHA/" packaging/screennest.rb.template > packaging/screennest.rb
echo "Archive: $ZIP"
echo "SHA256:  $SHA"
echo "Corresponding source (distribute alongside the app): $SOURCE_ZIP"
shasum -a 256 "$SOURCE_ZIP"
echo "Review packaging/screennest.rb before any separate publication."
