@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
title ElectroGraph - Prepare offline package
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0source\prepare-runtime.ps1"
set "EG_EXIT=%errorlevel%"
if not "%EG_EXIT%"=="0" echo [ERROR] Preparation failed. See the messages above.
pause
exit /b %EG_EXIT%
