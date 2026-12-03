// Optional desktop build with Electron (works with a portable Node.js).
//   cd desktop
//   npm install
//   npm start
const { app, BrowserWindow } = require('electron');
const path = require('path');

// Render through OpenGL, same as the Play launcher
app.commandLine.appendSwitch('use-angle', 'gl');
app.commandLine.appendSwitch('ignore-gpu-blocklist');

function createWindow() {
  const win = new BrowserWindow({
    width: 1280,
    height: 800,
    backgroundColor: '#000000',
    autoHideMenuBar: true,
    title: 'Voxelcraft',
    webPreferences: { contextIsolation: true },
  });
  win.loadFile(path.join(__dirname, '..', 'index.html'));
}

app.whenReady().then(createWindow);
app.on('window-all-closed', () => app.quit());
