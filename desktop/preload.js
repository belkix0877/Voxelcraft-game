// Gives the game a small, safe bridge for desktop-only settings (the graphics API).
const { contextBridge, ipcRenderer } = require('electron');
contextBridge.exposeInMainWorld('voxelcraftDesktop', {
  graphics: () => ipcRenderer.invoke('graphics:get'),
  setGraphicsApi: (api) => ipcRenderer.invoke('graphics:set', api),
});
