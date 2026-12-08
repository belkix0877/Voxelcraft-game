@echo off
rem Voxelcraft launcher options: graphics API and how the game opens. Saved in launcher.ini.
setlocal EnableExtensions
set "HERE=%~dp0"
set "INI=%HERE%launcher.ini"
echo.
echo  Voxelcraft - launcher options
echo  ------------------------------------------------------------
echo  Graphics API
echo    1  OpenGL     works on most PCs (default)
echo    2  DirectX    Direct3D 11, often the fastest on Windows
echo    3  Vulkan     newer graphics cards with up-to-date drivers
echo    4  Software   no graphics card: draws on the CPU (slow)
echo  ------------------------------------------------------------
echo  If the game shows a graphics error after switching, run this again and pick OpenGL.
echo.
choice /c 1234 /n /m " Press 1, 2, 3 or 4: "
if errorlevel 4 (set "R=software") else if errorlevel 3 (set "R=vulkan") else if errorlevel 2 (set "R=directx") else (set "R=opengl")
echo.
echo  How should the game open?
echo    1  In its own window, like an app (default)
echo    2  In a normal browser window, with tabs and an address bar
echo.
choice /c 12 /n /m " Press 1 or 2: "
if errorlevel 2 (set "M=browser") else (set "M=window")
if exist "%INI%" (findstr /v /b /i /c:"renderer=" /c:"mode=" "%INI%" > "%INI%.tmp") else (type nul > "%INI%.tmp")
echo renderer=%R%>> "%INI%.tmp"
echo mode=%M%>> "%INI%.tmp"
move /y "%INI%.tmp" "%INI%" > nul
echo.
echo  Saved: graphics API %R%, opens in %M% mode.
choice /c YN /n /m " Start Voxelcraft now? (Y/N): "
if not errorlevel 2 call "%HERE%Play.bat"
