#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
mode=${1:-release}
case "$mode" in
    release)
        parent="$PWD/.local/build"
        name='TRASSIR'
        ;;
    qa-fresh)
        parent="$PWD/.local/QA Чистая установка"
        name='TRASSIR QA Fresh'
        ;;
    qa-upgrade)
        parent="$PWD/.local/QA Обновление"
        name='TRASSIR QA Upgrade'
        ;;
    *)
        echo 'Usage: scripts/build.sh [release|qa-fresh|qa-upgrade]' >&2
        exit 2
        ;;
esac

mkdir -p "$parent" "$PWD/.local/tmp" "$PWD/.local/module-cache"
export TMPDIR="$PWD/.local/tmp/"
stage=$(mktemp -d "$parent/.build.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
bundle="$stage/$name.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"

cp Resources/Info.plist "$bundle/Contents/Info.plist"
cp Resources/Components.json "$bundle/Contents/Resources/"
if [[ -n "${TRASSIR_ICON_FILE:-}" ]]; then
    /usr/bin/sips -g format "$TRASSIR_ICON_FILE" | /usr/bin/grep -Eq 'format: icns$'
    cp "$TRASSIR_ICON_FILE" "$bundle/Contents/Resources/TRASSIR.icns"
    /usr/libexec/PlistBuddy -c 'Add :CFBundleIconFile string TRASSIR.icns' "$bundle/Contents/Info.plist"
fi
if [[ "$mode" == qa-* ]]; then
    plist="$bundle/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier io.github.fenixssa.trassirmac.$mode" "$plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleName $name" -c "Set :CFBundleDisplayName $name" "$plist"
    /usr/libexec/PlistBuddy -c 'Add :TrassirDisposableProfile bool true' "$plist"
fi

swift_options=(-swift-version 5 -target arm64-apple-macos14.0 -O -module-cache-path "$PWD/.local/module-cache")
sdk_version=$(xcrun --sdk macosx --show-sdk-version)
if (( ${sdk_version%%.*} >= 26 )); then
    swift_options+=(-D TRASSIR_LIQUID_GLASS)
fi
xcrun swiftc "${swift_options[@]}" \
    Sources/*.swift -o "$bundle/Contents/MacOS/TrassirMac"
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"

# Keep the previous bundle available if promotion fails.
destination="$parent/$name.app"
if [[ -e "$destination" ]]; then
    mv "$destination" "$stage/previous.app"
fi
if ! mv "$bundle" "$destination"; then
    if [[ -d "$stage/previous.app" ]]; then
        mv "$stage/previous.app" "$destination"
    fi
    exit 1
fi
printf '%s\n' "$destination"
