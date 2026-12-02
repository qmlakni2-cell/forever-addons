@echo off
cd /d "%~dp0"
if not exist Sync.ps1 powershell -NoProfile -Command "iwr https://raw.githubusercontent.com/qmlakni2-cell/forever-addons/main/Sync.ps1 -OutFile Sync.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File Sync.ps1
pause
