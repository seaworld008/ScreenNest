#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'if [[ -f "$tmp/tests" ]]; then rm "$tmp/tests"; fi; rmdir "$tmp"' EXIT
sources=(Sources/*.swift)
swiftc -warnings-as-errors -module-name ScreenNestTests -target "$(uname -m)-apple-macos13" \
    ${sources:#Sources/main.swift} Tests/*.swift -o "$tmp/tests"
"$tmp/tests" "$@"
