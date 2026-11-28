#!/bin/zsh
set -eu
cd "${0:A:h:h}"
swift build --arch arm64 --arch x86_64 -c release --product TakeABreak
app="dist/TakeABreak.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build --arch arm64 --arch x86_64 -c release --show-bin-path)/TakeABreak" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
# Sign the readable workflow locally so the repository contains no Apple ID signing record.
shortcut_dir=$(mktemp -d .build/shortcut.XXXXXX)
trap 'rm -rf "$shortcut_dir"' EXIT
plutil -convert binary1 -o "$shortcut_dir/unsigned.shortcut" Resources/Lock.plist
shortcuts sign --mode anyone --input "$shortcut_dir/unsigned.shortcut" --output "$shortcut_dir/TakeABreak Lock.shortcut"
cp "$shortcut_dir/TakeABreak Lock.shortcut" "$app/Contents/Resources/"
swift scripts/make-icon.swift Resources/StretchMaster.png .build/AppIcon.iconset "$app/Contents/Resources"
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
