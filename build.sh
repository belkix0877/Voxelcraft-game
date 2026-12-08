#!/usr/bin/env bash
# Builds the Windows and macOS downloads from the shared source tree.
#   ./build.sh            run the engine tests, then write dist/Voxelcraft-<version>-{windows,mac}.zip
#   ./build.sh --no-test  skip the tests
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$PWD"

VERSION="$(sed -n "s/.*version: '\([0-9.]*\)'.*/\1/p" game/js/00_core.js | head -1)"
[ -n "$VERSION" ] || { echo "Couldn't read the version from game/js/00_core.js" >&2; exit 1; }
SHORT="${VERSION%.0}"

if [ "${1:-}" != "--no-test" ]; then
  echo "Running engine tests…"
  node game/tools/logic.test.js
fi

DIST="$ROOT/dist"
STAGE="$DIST/stage"
rm -rf "$STAGE"
mkdir -p "$STAGE"

copy_game() { # copy_game <dest>
  mkdir -p "$1"
  cp -R game/index.html game/css game/js game/data game/tools "$1/"
}
copy_desktop() { # copy_desktop <dest>
  mkdir -p "$1/desktop"
  cp desktop/main.js desktop/preload.js desktop/package.json "$1/desktop/"
}

# ── Windows: a plain folder with Play.bat ──
W="$STAGE/windows/Voxelcraft"
copy_game "$W"
copy_desktop "$W"
cp platform/windows/Play.bat "platform/windows/Create Desktop Shortcut.bat" "platform/windows/Launcher Options.bat" "platform/windows/Play in Browser.bat" platform/windows/launcher.ini platform/windows/Voxelcraft.ico "$W/"
cp platform/windows/README.md "$W/README.md"
cp CHANGELOG.md "$W/CHANGELOG.md"
# batch and ini files must keep Windows line endings
for f in "$W"/*.bat "$W"/launcher.ini; do sed -i 's/\r$//; s/$/\r/' "$f"; done

# ── macOS: Voxelcraft.app with the game inside ──
M="$STAGE/mac/Voxelcraft"
mkdir -p "$M"
cp -R platform/mac/Voxelcraft.app "$M/"
copy_game "$M/Voxelcraft.app/Contents/Resources/game"
cp platform/mac/GUIDE.md "$M/Voxelcraft.app/Contents/Resources/game/README.md"
cp platform/mac/README.md "$M/README.md"
cp CHANGELOG.md "$M/CHANGELOG.md"
copy_desktop "$M"
sed -i "s|<key>CFBundleShortVersionString</key><string>[^<]*</string>|<key>CFBundleShortVersionString</key><string>$SHORT</string>|; s|<key>CFBundleVersion</key><string>[^<]*</string>|<key>CFBundleVersion</key><string>$VERSION</string>|" "$M/Voxelcraft.app/Contents/Info.plist"
chmod 755 "$M/Voxelcraft.app/Contents/MacOS/Voxelcraft"

# keep the desktop wrapper's version in step
sed -i "s/\"version\": \"[^\"]*\"/\"version\": \"$VERSION\"/" "$W/desktop/package.json" "$M/desktop/package.json"

rm -f "$DIST/Voxelcraft-$VERSION-windows.zip" "$DIST/Voxelcraft-$VERSION-mac.zip"
(cd "$STAGE/windows" && zip -qr -X "$DIST/Voxelcraft-$VERSION-windows.zip" Voxelcraft)
(cd "$STAGE/mac" && zip -qr -X -y "$DIST/Voxelcraft-$VERSION-mac.zip" Voxelcraft)
rm -rf "$STAGE"

echo "Built:"
ls -lh "$DIST"/Voxelcraft-"$VERSION"-*.zip
