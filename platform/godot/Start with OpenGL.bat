@echo off
rem Starts Voxelcraft with the OpenGL renderer, for graphics that can't run Vulkan or DirectX 12.
rem The game remembers the choice, so afterwards Voxelcraft.exe starts with OpenGL too
rem (change it any time in Settings -> Graphics -> Graphics API).
start "" "%~dp0Voxelcraft.exe" --rendering-method gl_compatibility --rendering-driver opengl3
