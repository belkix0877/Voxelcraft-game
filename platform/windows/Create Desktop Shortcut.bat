@echo off
rem Adds Voxelcraft shortcuts to your desktop and Start menu. No admin rights needed.
setlocal
set "HERE=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$sh = New-Object -ComObject WScript.Shell;" ^
  "foreach ($dir in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'))) {" ^
  "  $s = $sh.CreateShortcut((Join-Path $dir 'Voxelcraft.lnk'));" ^
  "  $s.TargetPath = '%HERE%Play.bat'; $s.WorkingDirectory = '%HERE%'; $s.IconLocation = '%HERE%Voxelcraft.ico';" ^
  "  $s.WindowStyle = 7; $s.Description = 'Voxelcraft'; $s.Save() }"
if errorlevel 1 (
  echo Couldn't create the shortcuts. You can still start the game with Play.bat.
) else (
  echo Voxelcraft shortcuts were added to your desktop and Start menu.
)
pause
