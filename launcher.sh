#!/bin/sh
# Builds the mixLauncher app from this repository's *.swift files into
# <mixVI checkout>/target/mixLauncher.app and opens it. Only the Xcode
# command line tools are needed; the sources also open in Xcode as plain
# Swift files.
#
#   ./launcher.sh            build if changed, then open
#   ./launcher.sh --build    build only
#   ./launcher.sh --check    print the checks the window shows
#
# The mixVI checkout is MIXVI_ROOT, else a sibling ../mixVI or ../src. The app
# is built inside it so the app finds that checkout on its own.
#
# The app keeps no game data. It edits game_dir in mix.toml and starts
# tools/macos/play-main-mac.sh with MIX_MIXVI_PROFILE=1. An icon at
# ~/Library/Application Support/mixVI/launcher.icns (or MIXVI/launcher.icns)
# is used when present.
set -eu
src=$(cd "$(dirname "$0")" && pwd -P)
root=
use() { [ -x "$1/tools/macos/play-main-mac.sh" ] && root=$(cd "$1" && pwd -P); }
if [ -n "${MIXVI_ROOT:-}" ]; then
    use "$MIXVI_ROOT" || true # an explicit MIXVI_ROOT is the only candidate
else
    use "$src/../mixVI" || use "$src/../src" || true
fi
if [ -z "$root" ]; then
    echo "launcher.sh: no mixVI checkout found at ${MIXVI_ROOT:-../mixVI or ../src}; set MIXVI_ROOT to it" >&2
    exit 1
fi
mkdir -p "$root/target"
app="$root/target/mixLauncher.app"
bin="$app/Contents/MacOS/mixLauncher"
icon="$HOME/Library/Application Support/mixVI/launcher.icns"
[ -f "$icon" ] || icon="$HOME/Library/Application Support/MIXVI/launcher.icns"

stale=0
[ -x "$bin" ] && [ -f "$app/Contents/Resources/mixVI.icns" ] || stale=1
for f in "$src"/*.swift "$src"/Pads/*.png "$0" "$icon"; do
    [ -f "$f" ] && [ "$f" -nt "$bin" ] && stale=1
done

if [ "$stale" = 1 ]; then
    echo "launcher.sh: building $app" >&2
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    build=$(mktemp "$root/target/mixvi-launcher.XXXXXXXX")
    if ! swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos15.0 \
        "$src"/*.swift -o "$build"; then
        rm -f "$build"
        echo "launcher.sh: the Swift build failed" >&2
        exit 1
    fi
    mv "$build" "$bin"
    mkdir -p "$app/Contents/Resources/Pads"
    cp "$src"/Pads/*.png "$app/Contents/Resources/Pads/"
    # The identifier stays org.mixvi.launcher: saved settings live under it.
    cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>mixLauncher</string>
    <key>CFBundleIdentifier</key><string>org.mixvi.launcher</string>
    <key>CFBundleName</key><string>mixLauncher</string>
    <key>CFBundleDisplayName</key><string>mixLauncher</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
    if [ -f "$icon" ]; then
        install -m 644 "$icon" "$app/Contents/Resources/mixVI.icns"
    elif [ -f "$app/Contents/Resources/mixVI.icns" ] && [ "$app/Contents/Resources/mixVI.icns" -nt "$src/Icon.swift" ]; then
        : # reuse existing generated .icns when Icon.swift has not changed
    else
        # The icon the app draws itself, at every size an .icns holds.
        set_dir=$(mktemp -d "$root/target/mixvi-icon.XXXXXXXX")
        trap 'rm -rf "$set_dir"' EXIT
        iconset="$set_dir/mixVI.iconset"
        mkdir "$iconset"
        "$bin" --write-icon "$set_dir/1024.png"
        for s in 16 32 128 256 512; do
            sips -z $s $s "$set_dir/1024.png" --out "$iconset/icon_${s}x${s}.png" > /dev/null
            d=$((s * 2))
            sips -z $d $d "$set_dir/1024.png" --out "$iconset/icon_${s}x${s}@2x.png" > /dev/null
        done
        iconutil -c icns "$iconset" -o "$app/Contents/Resources/mixVI.icns"
        rm -rf "$set_dir"
        trap - EXIT
    fi
    /usr/libexec/PlistBuddy -c 'Add :CFBundleIconFile string mixVI.icns' "$app/Contents/Info.plist"
    # On macOS 26 and newer the Dock shrinks an .icns-only icon into a grey
    # frame. With Xcode's actool the same icon is also built as an Icon
    # Composer icon (Assets.car), which the system draws in its own shape.
    actool=$(xcrun -f actool 2> /dev/null || ls /Applications/Xcode*.app/Contents/Developer/usr/bin/actool 2> /dev/null | head -n 1 || true)
    if [ ! -f "$icon" ] && [ -n "$actool" ]; then
        set_dir=$(mktemp -d "$root/target/mixvi-icon.XXXXXXXX")
        trap 'rm -rf "$set_dir"' EXIT
        mkdir -p "$set_dir/AppIcon.icon/Assets"
        "$bin" --write-icon-layer "$set_dir/AppIcon.icon/Assets/VI.png"
        cat > "$set_dir/AppIcon.icon/icon.json" <<'ICON'
{
  "fill" : { "linear-gradient" : [ "srgb:0.14000,0.10000,0.24000,1.00000", "srgb:0.06000,0.05000,0.11000,1.00000" ] },
  "groups" : [ {
    "layers" : [ { "image-name" : "VI.png", "name" : "VI" } ],
    "shadow" : { "kind" : "neutral", "opacity" : 0.5 },
    "translucency" : { "enabled" : false, "value" : 0.5 }
  } ],
  "supported-platforms" : { "squares" : [ "macOS" ] }
}
ICON
        if "$actool" "$set_dir/AppIcon.icon" --compile "$set_dir" --app-icon AppIcon --platform macosx \
            --target-device mac --minimum-deployment-target 15.0 \
            --output-partial-info-plist "$set_dir/partial.plist" > /dev/null 2>&1 && [ -f "$set_dir/Assets.car" ]; then
            install -m 644 "$set_dir/Assets.car" "$app/Contents/Resources/Assets.car"
            /usr/libexec/PlistBuddy -c 'Add :CFBundleIconName string AppIcon' "$app/Contents/Info.plist"
        else
            echo "launcher.sh: actool could not build the icon; keeping the .icns" >&2
        fi
        rm -rf "$set_dir"
        trap - EXIT
    fi
    plutil -lint -s "$app/Contents/Info.plist"
    codesign --force --sign - "$app"
    touch "$app"
fi

case "${1:-}" in
    --build) ;;
    --check) shift; exec "$bin" --check "$@" ;;
    *) open "$app" ;;
esac
