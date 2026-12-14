# Voxelcraft 5.4 for macOS

A block-building survival sandbox. Nothing to install, no admin password, no internet connection.

## Play

1. Unzip the download. You can drag **Voxelcraft.app** into Applications or leave it anywhere.
2. Double-click **Voxelcraft.app**.

The game opens in its own GPU-accelerated window using Google Chrome, Microsoft Edge or Brave if you have one of them, and Safari otherwise. Chrome, Edge or Brave give the smoothest result.

### First launch: "Voxelcraft can't be opened"

macOS blocks downloaded apps that aren't signed by a registered Apple developer. Allow it once:

- **macOS 15 Sequoia and later:** double-click the app and close the warning. Then open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to Voxelcraft.
- **macOS 14 and earlier:** right-click (or Control-click) **Voxelcraft.app**, choose **Open**, then click **Open**.
- **Or in Terminal:** `xattr -dr com.apple.quarantine /path/to/Voxelcraft.app`

## Saves

- **Chrome, Edge or Brave:** worlds are kept in `~/Library/Application Support/Voxelcraft`.
- **Safari:** worlds are kept in Safari's website storage.
- **Moving worlds:** **Export world file** on the world list makes a file you can back up or open on Windows; **Import world file…** loads one.

## Mac notes

- **Right-click alternatives:** two-finger click or Control-click both work as right-click, in the world and in inventories.
- **Function keys:** F1, F2 and F3 (hide HUD, screenshot, debug) usually need the **fn** key.
- **Launcher options:** hold **Option** while opening Voxelcraft to choose the graphics API (**Metal**, the default and fastest on Macs, or **OpenGL**) and whether the game opens **in its own window** or **in a normal browser window**. Your choice is remembered. DirectX is Windows-only, and Chrome can't use Vulkan on a Mac.
- **Graphics info:** **Settings → Graphics** and **F3** show which GPU and graphics API the game is using.
- **If graphics look wrong** (flickering or missing terrain), hold Option while opening Voxelcraft and pick OpenGL.
- **Smoother play on older Macs:** choose the Low or Medium preset, set **High-resolution screens** to Performance, and set **Shading** to Fast. Retina screens otherwise draw up to four times as many pixels.
- **Custom controls:** every control can be rebound under **Settings → Controls**.

## Full guide

The complete guide (controls, settings, blocks, recipes, version history) is inside the app: right-click **Voxelcraft.app** → **Show Package Contents** → `Contents/Resources/game/README.md`.

## Optional: desktop app with Electron

With Node.js: `cd desktop`, then `npm install`, then `npm start`.
