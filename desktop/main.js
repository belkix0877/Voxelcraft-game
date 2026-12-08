// Optional desktop build with Electron (works with a portable Node.js).
//   cd desktop
//   npm install
//   npm start
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const path = require('path');

// Windows: render through OpenGL, same as the Play launcher. macOS: keep Chrome's default (Metal),
// which is faster than Apple's deprecated OpenGL.
if (process.platform !== 'darwin') app.commandLine.appendSwitch('use-angle', 'gl');
app.commandLine.appendSwitch('ignore-gpu-blocklist');

// The game sits next to this folder on Windows and inside Voxelcraft.app on macOS
function gamePage() {
  const candidates = [
    path.join(__dirname, '..', 'index.html'),
    path.join(__dirname, '..', 'Voxelcraft.app', 'Contents', 'Resources', 'game', 'index.html'),
    path.join(__dirname, '..', 'game', 'index.html'),
  ];
  return candidates.find((p) => fs.existsSync(p)) || candidates[0];
}

function createWindow() {
  const win = new BrowserWindow({
    width: 1280,
    height: 800,
    backgroundColor: '#000000',
    autoHideMenuBar: true,
    title: 'Voxelcraft',
    webPreferences: { contextIsolation: true },
  });
  win.loadFile(gamePage());
}

app.whenReady().then(createWindow);
app.on('window-all-closed', () => app.quit());
app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
