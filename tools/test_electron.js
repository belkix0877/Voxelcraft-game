// Electron smoke test: boots the desktop window headlessly (xvfb), loads the
// real index.html, waits for the game to initialize, creates a world, then
// reports success and exits. Run with: xvfb-run -a electron tools/test_electron.js
const { app, BrowserWindow } = require("electron");
const path = require("path");

// software WebGL for headless CI
app.commandLine.appendSwitch("enable-unsafe-swiftshader");
app.commandLine.appendSwitch("use-gl", "angle");
app.commandLine.appendSwitch("use-angle", "swiftshader");
app.commandLine.appendSwitch("no-sandbox");
app.disableHardwareAcceleration();

let failed = false;

app.whenReady().then(async () => {
  const win = new BrowserWindow({
    width: 800,
    height: 600,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, "..", "electron", "preload.js"),
      contextIsolation: true,
      nodeIntegration: false,
      offscreen: false,
    },
  });

  win.webContents.on("console-message", (e, level, message) => {
    if (level === 3) console.log("[renderer-error]", message);
  });

  try {
    await win.loadFile(path.join(__dirname, "..", "index.html"));
    // wait for game init
    const ok = await win.webContents.executeJavaScript(`
      (async () => {
        const start = Date.now();
        while (!window.__game && Date.now() - start < 20000) {
          await new Promise(r => setTimeout(r, 200));
        }
        if (!window.__game) return { ok:false, reason:'game never initialized' };
        window.__game.newWorld('electron-test', 'survival');
        await new Promise(r => setTimeout(r, 2000));
        const g = window.__game;
        return {
          ok: true,
          desktop: !!(window.voxelcraftDesktop && window.voxelcraftDesktop.isDesktop),
          chunks: g.loadedChunks.size,
          atlas: g.atlas.texture !== null,
          sounds: Object.keys(g.sounds.buffers).length,
          running: g.running,
        };
      })()
    `);
    console.log("ELECTRON RESULT:", JSON.stringify(ok));
    if (!ok.ok || ok.chunks < 3 || !ok.atlas) failed = true;
  } catch (e) {
    console.log("ELECTRON EXCEPTION:", e.message);
    failed = true;
  }

  win.destroy();
  app.quit();
  process.exitCode = failed ? 1 : 0;
});

app.on("window-all-closed", () => app.quit());
