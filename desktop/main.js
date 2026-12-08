// Optional desktop build with Electron (works with a portable Node.js).
//   cd desktop
//   npm install
//   npm start
const { app, BrowserWindow, ipcMain } = require('electron');
const fs = require('fs');
const path = require('path');

// Graphics API, chosen in the game's settings (or desktop-settings.json in the app's user-data folder).
// Windows: opengl (default) | directx | vulkan · macOS: metal (default) | opengl · Linux: opengl (default) | vulkan
const APIS = { win32: ['opengl', 'directx', 'vulkan'], darwin: ['metal', 'opengl'], linux: ['opengl', 'vulkan'] }[process.platform] || ['opengl'];
const ANGLE = { opengl: 'gl', directx: 'd3d11', vulkan: 'vulkan', metal: 'metal' };
const settingsFile = path.join(app.getPath('userData'), 'desktop-settings.json');
function readSettings() { try { return JSON.parse(fs.readFileSync(settingsFile, 'utf8')); } catch (e) { return {}; } }
const settings = readSettings();
const api = APIS.includes(settings.api) ? settings.api : APIS[0];
app.commandLine.appendSwitch('use-angle', ANGLE[api]);
app.commandLine.appendSwitch('ignore-gpu-blocklist');

// the game asks for a different API: save it and restart (the API is fixed once the GPU process starts)
ipcMain.handle('graphics:get', () => ({ api, apis: APIS, platform: process.platform }));
ipcMain.handle('graphics:set', (e, next) => {
  if (!APIS.includes(next) || next === api) return false;
  fs.mkdirSync(path.dirname(settingsFile), { recursive: true });
  fs.writeFileSync(settingsFile, JSON.stringify(Object.assign(readSettings(), { api: next })));
  app.relaunch(); app.exit(0);
  return true;
});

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
    webPreferences: { contextIsolation: true, preload: path.join(__dirname, 'preload.js') },
  });
  win.loadFile(gamePage(), { hash: 'api=' + api });
}

app.whenReady().then(createWindow);
app.on('window-all-closed', () => app.quit());
app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });
