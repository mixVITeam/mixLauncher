#!/bin/sh
# Builds mixLauncher.app and zips it for a GitHub release.
#
#   ./release.sh v1.2            build and write target/mixLauncher-v1.2.zip
#   ./release.sh v1.2 --publish  also create the release on mixVITeam/mixLauncher
#
# The app is ad-hoc signed: on first launch users right-click it and choose Open.
set -eu
tag=${1:?usage: ./release.sh <tag> [--publish]}
src=$(cd "$(dirname "$0")" && pwd -P)
"$src/launcher.sh" --build
app=$(ls -d "${MIXVI_ROOT:-$src/../mixVI}/target/mixLauncher.app" "$src/../src/target/mixLauncher.app" 2>/dev/null | head -n1)
[ -d "$app" ] || { echo "release.sh: no built app found" >&2; exit 1; }
zip="$(dirname "$app")/mixLauncher-$tag.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "release.sh: wrote $zip"
if [ "${2:-}" = "--publish" ]; then
    gh release create "$tag" "$zip" -R mixVITeam/mixLauncher --title "mixLauncher $tag" --notes \
"Download mixLauncher-$tag.zip, unzip it and move mixLauncher.app to Applications.
First launch: right-click the app and choose Open (it is not notarized).
With no mixVI checkout, choose Download mixVI: it clones mixVI and runs setup, about an hour the first time."
fi
