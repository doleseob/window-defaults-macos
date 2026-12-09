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
signing=()
if [[ -n ${WINDOW_DEFAULTS_INSTALLER_IDENTITY:-} ]]; then
    signing=(--sign "$WINDOW_DEFAULTS_INSTALLER_IDENTITY" --timestamp)
fi

make_installer() {
    local filename="$1" mode="$2" package_dir
    package_dir="$stage/$mode"
    mkdir -p "$package_dir/scripts"
    cp installer/scripts/{preinstall,postinstall} "$package_dir/scripts/"
    cp installer/Components.plist "$package_dir/components.plist"
    if [[ "$mode" == clean ]]; then
        touch "$package_dir/scripts/clean-install"
    else
        /usr/libexec/PlistBuddy -c 'Set :0:BundleOverwriteAction update' "$package_dir/components.plist"
    fi
    pkgbuild --root "$stage/payload" --component-plist "$package_dir/components.plist" \
        --scripts "$package_dir/scripts" --install-location /Applications --identifier local.windowdefaults.app.pkg \
        --version "$version" "$package_dir/WindowDefaults-component.pkg"
    local product_args=(--distribution installer/Distribution.xml --package-path "$package_dir")
    if [[ ${#signing[@]} -gt 0 ]]; then product_args+=("${signing[@]}"); fi
    productbuild "${product_args[@]}" "$package_dir/$filename"
    if [[ -n ${WINDOW_DEFAULTS_NOTARY_PROFILE:-} ]]; then
        xcrun notarytool submit "$package_dir/$filename" --keychain-profile "$WINDOW_DEFAULTS_NOTARY_PROFILE" --wait
        xcrun stapler staple "$package_dir/$filename"
        xcrun stapler validate "$package_dir/$filename"
    fi
    mv "$package_dir/$filename" "build/dist/$filename"
    (cd build/dist && shasum -a 256 "$filename" > "$filename.sha256")
    printf '%s\n' "$PWD/build/dist/$filename"
}

make_installer "WindowDefaults-$version.pkg" update
make_installer "WindowDefaults-$version-Clean.pkg" clean
