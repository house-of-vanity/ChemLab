@echo off
setlocal
for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine*") do (
  for %%G in ("%%~fD\Godot*_win64.exe") do if exist "%%~fG" (
    start "ChemLab" "%%~fG" --path "%~dp0game" --rendering-method forward_plus
    exit /b 0
  )
)
echo Godot not found. Install: winget install --id GodotEngine.GodotEngine --exact
pause
