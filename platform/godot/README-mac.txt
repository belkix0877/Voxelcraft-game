Voxelcraft for macOS
====================

Drag Voxelcraft.app wherever you like (Applications is fine) and open it.

The first time, macOS may say the app is from an unidentified developer: right-click (or
Control-click) Voxelcraft.app, choose Open, then Open again. You only need to do this once.

Your worlds and settings are saved in ~/Library/Application Support/Voxelcraft.

Graphics: the game uses OpenGL on a Mac. Settings -> Graphics -> Graphics API can switch to
"Metal (via Vulkan)", which can be faster on some Macs: the game tries it in a quick test launch first
(a small window opens for a moment) and only switches if it works.

If the game ever won't start, delete graphics.cfg in ~/Library/Application Support/Voxelcraft
(Finder: Go -> Go to Folder…, paste that path) to go back to OpenGL. Your worlds are not affected.
