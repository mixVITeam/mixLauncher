#!/bin/sh
# Builds mixLauncher.app into a drag-to-Applications .dmg for a GitHub release.
#
#   ./release.sh v1.2            build and write target/mixLauncher-v1.2.dmg
#   ./release.sh v1.2 --publish  also create the release on mixVITeam/mixLauncher
#
# The app is ad-hoc signed: on first launch users right-click it and choose Open.
set -eu
tag=${1:?usage: ./release.sh <tag> [--publish]}
src=$(cd "$(dirname "$0")" && pwd -P)
"$src/launcher.sh" --build
app=$(ls -d "${MIXVI_ROOT:-$src/../mixVI}/target/mixLauncher.app" "$src/../src/target/mixLauncher.app" 2>/dev/null | head -n1)
[ -d "$app" ] || { echo "release.sh: no built app found" >&2; exit 1; }
dmg="$(dirname "$app")/mixLauncher-$tag.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/mixLauncher.app"
ln -s /Applications "$stage/Applications"
rm -f "$dmg"
hdiutil create -quiet -volname "mixLauncher" -srcfolder "$stage" -fs HFS+ -format UDZO "$dmg"
echo "release.sh: wrote $dmg"
if [ "${2:-}" = "--publish" ]; then
    gh release create "$tag" "$dmg" -R mixVITeam/mixLauncher --title "mixLauncher $tag" --notes \
"Open mixLauncher-$tag.dmg and drag mixLauncher.app onto Applications.
First launch: right-click the app and choose Open (it is not notarized).
With no mixVI checkout, choose Download mixVI: it clones mixVI and runs setup, about an hour the first time."
fi
