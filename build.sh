#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
version="$(cat VERSION)"
if [[ ! "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
    printf 'Invalid version in VERSION: %s\n' "$version" >&2
    exit 1
fi
build_version="$(( BASH_REMATCH[1] + 1 )).${BASH_REMATCH[2]}.${BASH_REMATCH[3]}"
app="$PWD/build/Window Defaults.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp Assets/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp -R Resources/. "$app/Contents/Resources/"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $build_version" "$app/Contents/Info.plist"

read -r -a architectures <<< "${WINDOW_DEFAULTS_ARCHS:-$(uname -m)}"
binaries=()
for architecture in "${architectures[@]}"; do
    case "$architecture" in
        arm64|x86_64) ;;
        *) printf 'Unsupported architecture: %s\n' "$architecture" >&2; exit 1 ;;
    esac
    binary="$PWD/build/WindowDefaults-$architecture"
    xcrun swiftc -O -target "$architecture-apple-macosx13.0" -module-cache-path "$PWD/build/ModuleCache/$architecture" \
        Sources/*.swift -o "$binary"
    binaries+=("$binary")
done
xcrun lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/WindowDefaults"

if [[ -n ${WINDOW_DEFAULTS_APP_IDENTITY:-} ]]; then
    timestamp=--timestamp
    if [[ ${WINDOW_DEFAULTS_DEVELOPMENT_SIGNING:-0} == 1 ]]; then timestamp=--timestamp=none; fi
    codesign --force --options runtime "$timestamp" --sign "$WINDOW_DEFAULTS_APP_IDENTITY" "$app"
else
    codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
printf '%s\n' "$app"
