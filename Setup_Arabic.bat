@echo off
setlocal
set "ROOT_DIR=%~dp0"
if "%ROOT_DIR:~-1%"=="\" set "ROOT_DIR=%ROOT_DIR:~0,-1%"
set "UI_SCRIPT=%ROOT_DIR%\tools\launcher_ui.ps1"

if not exist "%UI_SCRIPT%" (
    echo [ERROR] Missing tools\launcher_ui.ps1
    pause
    exit /b 1
)

start "" powershell -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%UI_SCRIPT%" -RootDir "%ROOT_DIR%"
exit /b 0
