Highloam for Windows
======================

Double-click Highloam.exe to play. Nothing to install.

If Windows SmartScreen warns about an unknown publisher, click "More info", then "Run anyway".
Your worlds and settings are saved in %APPDATA%\Voxelcraft.
(The folder keeps the game's first name, so your worlds from Voxelcraft are simply there.)

If the game doesn't start (older graphics that can't run Vulkan or DirectX 12), double-click
"Start with OpenGL.bat" instead. The game remembers it, so afterwards Highloam.exe works too.

Graphics: Settings -> Graphics -> Graphics API lets you choose DirectX 12, Vulkan or OpenGL
(the game tries a new choice in a quick test launch first, then restarts to switch). If the game
ever won't start, delete graphics.cfg in %APPDATA%\Voxelcraft to go back to automatic.

Playing with friends: the first time you open a world to them, Windows asks whether Highloam may use the network. Allow it
for private networks. To change it later: Windows Security -> Firewall & network protection -> Allow an app through firewall.

CREDITS.txt: who recorded the sounds, and the licences of the Godot engine. Pass it on with the game.
