#!/usr/bin/env bash
# Builds the Voxelcraft downloads from the Godot project:
#   dist/Voxelcraft-<version>-windows.zip   (Voxelcraft.exe + README)
#   dist/Voxelcraft-<version>-mac.zip       (Voxelcraft.app, ad-hoc signed + README)
# usage: tools/godot_export.sh [path/to/godot]   (needs the 4.3 export templates installed)
# PLAYTEST=1 builds Voxelcraft-<version>-playtest-*.zip instead: the same game with the "playtest" feature, which
# saves a screenshot every 10 s while a world is open (godot/ui/playtest_capture.gd), and adds PLAYTEST-SCREENSHOTS.txt
# and PLAYTEST-GUIDE.txt (what to try in this build: rewrite it for each test build). Release builds (no PLAYTEST)
# never have the capture or those files; the script stops if either would slip in.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${1:-${GODOT:-godot}}"
VERSION="$(sed -n 's/^config\/version="\([^"]*\)"/\1/p' godot/project.godot)"
[ -n "$VERSION" ] || { echo "no version in godot/project.godot" >&2; exit 1; }
echo "Voxelcraft $VERSION"
# the app's own version (macOS Info.plist, Windows file properties) follows project.godot
# (-i.bak works with both GNU sed and the BSD sed on macOS)
sed -i.bak -E "s/^(application\/(short_version|version))=\"[^\"]*\"/\1=\"$VERSION\"/; s/^(application\/(file_version|product_version))=\"[^\"]*\"/\1=\"$VERSION.0\"/" godot/export_presets.cfg && rm -f godot/export_presets.cfg.bak
"$GODOT" --headless --path godot --import >/dev/null 2>&1 || true
echo "running tests…"
# a build only goes out when every test passes (and the suite got to its summary line)
# (and no script error was logged: a GDScript runtime error skips the rest of that line but the test
# can still return "passed", so the log is checked too)
testlog="$(mktemp)"
"$GODOT" --headless --path godot -s res://tests/run_tests.gd >"$testlog" 2>&1 || true
result="$(grep -E "passed, [0-9]+ failed" "$testlog" | tail -1 || true)"
echo "${result:-the tests did not finish}"
if grep -qE "SCRIPT ERROR|Parse Error" "$testlog"; then
	grep -A1 -E "SCRIPT ERROR|Parse Error" "$testlog" | head -20 >&2
	result="script errors"
fi
grep -E "^FAIL " "$testlog" >&2 || true
rm -f "$testlog"
case "$result" in
	*" 0 failed") ;;
	*) echo "not building: fix the tests first" >&2; exit 1 ;;
esac
# headless runs can't compile shaders, so the shader test only checks for a forbidden "return" there; with
# xvfb (Linux, the cloud) every shader is also compiled on OpenGL, the renderer the Mac uses
if command -v xvfb-run >/dev/null 2>&1; then
	echo "compiling every shader on OpenGL…"
	shaderlog="$(mktemp)"
	TEST_FILTER=shaders xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path godot --rendering-driver opengl3 \
		--rendering-method gl_compatibility --resolution 1280x720 -s res://tests/run_tests.gd >"$shaderlog" 2>&1 || true
	shaders="$(grep -E "passed, [0-9]+ failed" "$shaderlog" | tail -1 || true)"
	echo "${shaders:-the shader test did not finish}"
	if ! echo "$shaders" | grep -q " 0 failed" || grep -q "SHADER ERROR" "$shaderlog"; then
		grep -E "^FAIL |SHADER ERROR" "$shaderlog" | head -20 >&2
		rm -f "$shaderlog"
		echo "not building: a shader doesn't compile" >&2; exit 1
	fi
	rm -f "$shaderlog"
else
	echo "(no xvfb-run here: shaders were only scanned, not compiled; run the game once on OpenGL to check)"
fi
rm -rf dist/godot && mkdir -p dist/godot/windows dist/godot/macos
SUFFIX=""
if [ "${PLAYTEST:-0}" = "1" ]; then
	SUFFIX="-playtest"
	cp godot/export_presets.cfg godot/export_presets.cfg.keep
	trap 'mv -f godot/export_presets.cfg.keep godot/export_presets.cfg' EXIT
	sed -i.bak 's/^custom_features=""/custom_features="playtest"/' godot/export_presets.cfg && rm -f godot/export_presets.cfg.bak
	echo "playtest build: screenshots every 10 s"
elif grep -q '^custom_features=".*playtest' godot/export_presets.cfg; then
	# a release build must never carry the screenshot capture (a playtest run that was cut off can leave it set)
	echo "export_presets.cfg still has the playtest feature: restore it (git checkout godot/export_presets.cfg)" >&2
	exit 1
fi
"$GODOT" --headless --path godot --export-release "Windows" ../dist/godot/windows/Voxelcraft.exe 2>&1 | grep -iE "error|warn" | grep -v "^$" || true
"$GODOT" --headless --path godot --export-release "macOS" ../dist/godot/macos/Voxelcraft.zip 2>&1 | grep -iE "error|warn" | grep -v "^$" || true
cp platform/godot/README-windows.txt dist/godot/windows/README.txt
cp platform/godot/WHATS-IN-THIS-BUILD.txt dist/godot/windows/
cp "platform/godot/Start with OpenGL.bat" dist/godot/windows/
if [ -n "$SUFFIX" ]; then
	cp platform/godot/PLAYTEST-SCREENSHOTS.txt platform/godot/PLAYTEST-GUIDE.txt dist/godot/windows/
fi
W="dist/Voxelcraft-$VERSION$SUFFIX-windows.zip"; M="dist/Voxelcraft-$VERSION$SUFFIX-mac.zip"
rm -f "$W" "$M"
(cd dist/godot/windows && zip -qr "../../../$W" .)
# the macOS export is a zip holding Voxelcraft.app; add the README next to it
rm -rf dist/godot/macos/out && mkdir -p dist/godot/macos/out
(cd dist/godot/macos/out && unzip -q ../Voxelcraft.zip && cp ../../../../platform/godot/README-mac.txt README.txt && cp ../../../../platform/godot/WHATS-IN-THIS-BUILD.txt . && { [ -z "$SUFFIX" ] || cp ../../../../platform/godot/PLAYTEST-SCREENSHOTS.txt ../../../../platform/godot/PLAYTEST-GUIDE.txt .; } && zip -qry "../../../../$M" .)
# release zips: no playtest files may slip in
if [ -z "$SUFFIX" ]; then
	names="$(unzip -Z1 "$W"; unzip -Z1 "$M")"
	if grep -qi playtest <<<"$names"; then echo "a release zip has playtest files: $(grep -i playtest <<<"$names")" >&2; exit 1; fi
fi
ls -la "$W" "$M"
