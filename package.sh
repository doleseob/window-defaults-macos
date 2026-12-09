#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
if [[ -n ${WINDOW_DEFAULTS_INSTALLER_IDENTITY:-} && -z ${WINDOW_DEFAULTS_APP_IDENTITY:-} ]]; then
    printf 'Set WINDOW_DEFAULTS_APP_IDENTITY for a signed installer.\n' >&2
    exit 1
fi
if [[ -n ${WINDOW_DEFAULTS_NOTARY_PROFILE:-} && -z ${WINDOW_DEFAULTS_INSTALLER_IDENTITY:-} ]]; then
    printf 'Set WINDOW_DEFAULTS_INSTALLER_IDENTITY for notarization.\n' >&2
    exit 1
fi

app="$(WINDOW_DEFAULTS_ARCHS='arm64 x86_64' ./build.sh)"
version="$(cat VERSION)"
stage="$(mktemp -d "$PWD/build/installer.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/payload" build/dist
ditto "$app" "$stage/payload/${app##*/}"
pkgbuild --root "$stage/payload" --component-plist installer/Components.plist \
    --scripts installer/scripts --install-location /Applications --identifier local.windowdefaults.app.pkg \
    --version "$version" "$stage/WindowDefaults-component.pkg"

signing=()
if [[ -n ${WINDOW_DEFAULTS_INSTALLER_IDENTITY:-} ]]; then
    signing=(--sign "$WINDOW_DEFAULTS_INSTALLER_IDENTITY" --timestamp)
fi
filename="WindowDefaults-$version.pkg"
product_args=(--distribution installer/Distribution.xml --package-path "$stage")
if [[ ${#signing[@]} -gt 0 ]]; then product_args+=("${signing[@]}"); fi
productbuild "${product_args[@]}" "$stage/$filename"
if [[ -n ${WINDOW_DEFAULTS_NOTARY_PROFILE:-} ]]; then
    xcrun notarytool submit "$stage/$filename" --keychain-profile "$WINDOW_DEFAULTS_NOTARY_PROFILE" --wait
    xcrun stapler staple "$stage/$filename"
    xcrun stapler validate "$stage/$filename"
fi
mv "$stage/$filename" "build/dist/$filename"
(cd build/dist && shasum -a 256 "$filename" > "$filename.sha256")
printf '%s\n' "$PWD/build/dist/$filename"
