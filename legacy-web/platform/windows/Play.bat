@echo off
rem Voxelcraft launcher - no install or admin rights needed.
rem Opens the game in its own window (or a browser tab: mode=browser, or "Play in Browser.bat")
rem using Microsoft Edge (or Chrome) with GPU
rem acceleration, a private profile under %LocalAppData%\Voxelcraft, and the graphics
rem options from launcher.ini.
setlocal EnableExtensions
set "HERE=%~dp0"
set "PAGE=%HERE%index.html"
set "URL=file:///%PAGE:\=/%"
set "PROFILE=%LocalAppData%\Voxelcraft\browser-profile"

set "CFG_renderer=opengl"
set "CFG_gpu=high"
set "CFG_browser=auto"
set "CFG_mode=window"
if exist "%HERE%launcher.ini" for /f "usebackq eol=; tokens=1,2 delims== " %%A in ("%HERE%launcher.ini") do set "CFG_%%A=%%B"
rem "Play.bat browser" or "Play.bat window" overrides launcher.ini for this launch
if /i "%~1"=="browser" set "CFG_mode=browser"
if /i "%~1"=="window" set "CFG_mode=window"

rem Graphics API (launcher.ini "renderer", or run "Launcher Options.bat"):
rem   opengl (default) | directx (Direct3D 11) | vulkan | software (CPU only, slow)
rem --ignore-gpu-blocklist turns on GPU acceleration for older drivers,
rem --enable-unsafe-swiftshader lets the game fall back to the CPU when there is no usable GPU.
set "API=opengl"
set "ANGLE=gl"
if /i "%CFG_renderer%"=="directx" (set "API=directx" & set "ANGLE=d3d11")
if /i "%CFG_renderer%"=="d3d11" (set "API=directx" & set "ANGLE=d3d11")
if /i "%CFG_renderer%"=="vulkan" (set "API=vulkan" & set "ANGLE=vulkan")
set "GFX=--use-angle=%ANGLE% --ignore-gpu-blocklist --enable-unsafe-swiftshader --enable-gpu-rasterization"
if /i "%CFG_renderer%"=="software" (set "API=software" & set "GFX=--use-angle=swiftshader --enable-unsafe-swiftshader")
if /i "%CFG_gpu%"=="high" set "GFX=%GFX% --force_high_performance_gpu"
rem tell the game which API was asked for, so it can say if the graphics driver fell back to another
set "URL=%URL%#api=%API%"

set "EDGE="
set "CHROME="
set "C1=%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe"
set "C2=%ProgramFiles%\Microsoft\Edge\Application\msedge.exe"
set "C3=%LocalAppData%\Microsoft\Edge\Application\msedge.exe"
set "C4=%ProgramFiles%\Google\Chrome\Application\chrome.exe"
set "C5=%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe"
set "C6=%LocalAppData%\Google\Chrome\Application\chrome.exe"
if exist "%C1%" set "EDGE=%C1%"
if not defined EDGE if exist "%C2%" set "EDGE=%C2%"
if not defined EDGE if exist "%C3%" set "EDGE=%C3%"
if exist "%C4%" set "CHROME=%C4%"
if not defined CHROME if exist "%C5%" set "CHROME=%C5%"
if not defined CHROME if exist "%C6%" set "CHROME=%C6%"

set "B="
if /i "%CFG_browser%"=="chrome" if defined CHROME set "B=%CHROME%"
if not defined B if defined EDGE set "B=%EDGE%"
if not defined B if defined CHROME set "B=%CHROME%"
if not defined B goto fallback

rem mode=window: the game in its own window (no tabs or address bar); mode=browser: a normal browser window.
rem Both use the same private profile, so worlds, settings and the graphics API are the same either way.
set "COMMON=--user-data-dir="%PROFILE%" --window-size=1280,800 --no-first-run --no-default-browser-check --autoplay-policy=no-user-gesture-required %GFX%"
if /i "%CFG_mode%"=="browser" (start "" "%B%" --new-window "%URL%" %COMMON%) else (start "" "%B%" --app="%URL%" %COMMON%)
goto :eof

:fallback
rem No Edge or Chrome found: open in the default browser instead.
start "" "%PAGE%"
