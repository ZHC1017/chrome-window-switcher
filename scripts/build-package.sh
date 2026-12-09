#!/bin/bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
build_root="$(mktemp -d "${TMPDIR:-/tmp}/chrome-window-switcher.XXXXXXXX")"
trap 'rm -rf -- "$build_root"' EXIT

package="$build_root/chrome-window-switcher-mac"
app="$package/Chrome Window Switcher Helper.app"
executable="$app/Contents/MacOS/ChromeWindowSwitcherHelper"
archive_name='chrome-window-switcher-mac.zip'

mkdir -p "$app/Contents/MacOS" "$repo_root/dist"
cp "$repo_root/native/Info.plist" "$app/Contents/Info.plist"
ditto "$repo_root/extension" "$package/extension"
install -m 755 "$repo_root/Install Helper.command" "$package/Install Helper.command"
cp "$repo_root/README.md" "$package/README.md"

for arch in arm64 x86_64; do
    xcrun --sdk macosx swiftc -O -target "${arch}-apple-macosx12.0" \
        -module-cache-path "$build_root/cache-$arch" \
        "$repo_root/native/main.swift" "$repo_root/native/ChromeWindows.swift" \
        -o "$build_root/helper-$arch"
done

xcrun lipo -create "$build_root/helper-arm64" "$build_root/helper-x86_64" -output "$executable"
codesign --force --sign - --options runtime \
    --entitlements "$repo_root/native/entitlements.plist" "$app"
codesign --verify --strict --all-architectures "$app"
ditto -c -k --keepParent "$package" "$build_root/$archive_name"
mv -f -- "$build_root/$archive_name" "$repo_root/dist/$archive_name"
printf '安装包已生成：dist/%s\n' "$archive_name"
