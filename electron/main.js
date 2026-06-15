// Electron main process: opens Voxelcraft in its own desktop window on
// Windows 11 (and macOS/Linux). Loads the same index.html the browser build
// uses, so both versions share one codebase.
const { app, BrowserWindow, Menu } = require("electron");
const path = require("path");

function createWindow() {
  const win = new BrowserWindow({
    width: 1280,
    height: 800,
    minWidth: 800,
    minHeight: 600,
    backgroundColor: "#0a0e1f",
    title: "Voxelcraft",
    icon: path.join(__dirname, "..", "assets", "icon.png"),
    webPreferences: {
      preload: path.join(__dirname, "preload.js"),
      contextIsolation: true,
      nodeIntegration: false,
      // local file game; keep webgl + audio enabled
      backgroundThrottling: false,
    },
  });

  // Hide the default menu bar for a cleaner game window (F11 still fullscreens).
  Menu.setApplicationMenu(null);

  win.loadFile(path.join(__dirname, "..", "index.html"));

  // F11 toggles fullscreen, F12 opens devtools (handy for debugging).
  win.webContents.on("before-input-event", (event, input) => {
    if (input.type === "keyDown") {
      if (input.key === "F11") {
        win.setFullScreen(!win.isFullScreen());
        event.preventDefault();
      } else if (input.key === "F12") {
        win.webContents.toggleDevTools();
        event.preventDefault();
      }
    }
  });

  return win;
}

app.whenReady().then(() => {
  createWindow();
  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});
