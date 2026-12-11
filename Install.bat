@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue; & '%~dp0Setup_Installer.ps1'"
if %errorlevel% neq 0 (
    echo GUI failed to open, falling back to console installer...
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer_core.ps1" -ConsoleMode
)
