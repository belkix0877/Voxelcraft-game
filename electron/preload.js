// Preload runs in an isolated context before the page loads. Voxelcraft's web
// build is fully self-contained (saves go to localStorage), so we only expose
// a tiny, read-only marker the game can use to detect the desktop build.
const { contextBridge } = require("electron");

contextBridge.exposeInMainWorld("voxelcraftDesktop", {
  isDesktop: true,
  platform: process.platform,
  version: process.versions.electron,
});
