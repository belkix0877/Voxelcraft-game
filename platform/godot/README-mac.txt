Highloam for macOS
====================

Drag Highloam.app wherever you like (Applications is fine) and open it.

The first time, macOS may say it can't check the app or that it's from an unidentified developer. You only need to
do this once:
- macOS 15 or later: try to open it, close the message, then go to System Settings -> Privacy & Security, scroll down
  and click "Open Anyway" beside Highloam.
- Older macOS: right-click (or Control-click) Highloam.app, choose Open, then Open again.

Your worlds and settings are saved in ~/Library/Application Support/Voxelcraft.
(The folder keeps the game's first name, so your worlds from Voxelcraft are simply there.)

Graphics: the game uses OpenGL on a Mac. Settings -> Graphics -> Graphics API can switch to
"Metal (via Vulkan)", which can be faster on some Macs: the game tries it in a quick test launch first
(a small window opens for a moment) and only switches if it works.

If the game ever won't start, delete graphics.cfg in ~/Library/Application Support/Voxelcraft
(Finder: Go -> Go to Folder…, paste that path) to go back to OpenGL. Your worlds are not affected.

Playing with friends: macOS 15 and later asks once whether Highloam may find devices on your local network. Click Allow,
whether you open your world or join one. To change it later: System Settings -> Privacy & Security -> Local Network.
If the macOS firewall asks about incoming connections, allow those too on the Mac whose world it is.

CREDITS.txt: who recorded the sounds, and the licences of the Godot engine. Pass it on with the game.
