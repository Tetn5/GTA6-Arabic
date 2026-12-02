@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"

set "PACK_PATH=%~dp0ar_strings_packed.bin"
set "FONT_PATH=%~dp0ar_font_patch.bin"
set "CFG_PATH=%~dp0arabic_paths.cfg"

echo ==================================================
echo   GTA VI Arabic Localization Launcher - by Tetn_5
echo   X: @Tetn_5   ^|   GitHub: github.com/Tetn5
echo ==================================================
echo.

if not exist "%PACK_PATH%" (
    echo [ERROR] Missing ar_strings_packed.bin in this folder!
    echo Make sure you extracted all files from the release .zip.
    pause
    exit /b 1
)

if not exist "%FONT_PATH%" (
    echo [ERROR] Missing ar_font_patch.bin in this folder!
    echo Make sure you extracted all files from the release .zip.
    pause
    exit /b 1
)

set "PORT_DIR="
set "GAME_DIR="

if exist "%CFG_PATH%" (
    for /f "usebackq tokens=1,* delims==" %%A in ("%CFG_PATH%") do (
        if /i "%%A"=="PORT_DIR" set "PORT_DIR=%%B"
        if /i "%%A"=="GAME_DIR" set "GAME_DIR=%%B"
    )
)

if not defined PORT_DIR (
    if exist "%~dp0Play-VIctory.cmd" set "PORT_DIR=%~dp0"
    if exist "%~dp0target\release\kelvaroq.exe" set "PORT_DIR=%~dp0"
)

:ask_port
if not defined PORT_DIR (
    set /p "PORT_DIR=Enter your Port folder path (VIctory / Kelvaroq): "
)
set "PORT_DIR=%PORT_DIR:"=%"
if not exist "%PORT_DIR%\Play-VIctory.cmd" if not exist "%PORT_DIR%\target\release\kelvaroq.exe" (
    echo [ERROR] Could not find Play-VIctory.cmd or target\release\kelvaroq.exe in:
    echo   "%PORT_DIR%"
    set "PORT_DIR="
    goto ask_port
)

:ask_game
if not defined GAME_DIR (
    set /p "GAME_DIR=Enter your GTA VI game folder path: "
)
set "GAME_DIR=%GAME_DIR:"=%"
if not exist "%GAME_DIR%" (
    echo [ERROR] Game folder does not exist: "%GAME_DIR%"
    set "GAME_DIR="
    goto ask_game
)

(
    echo PORT_DIR=%PORT_DIR%
    echo GAME_DIR=%GAME_DIR%
) > "%CFG_PATH%"

set "VICTORY_GAME_DIR=%GAME_DIR%"
set "VICTORY_ARABIC_PACK=%PACK_PATH%"
set "VICTORY_ARABIC_FONT=%FONT_PATH%"
set "VICTORY_ARABIC_MODE=hook"

echo [INFO] Launching with Arabic localization...
echo [INFO] Pack : "%VICTORY_ARABIC_PACK%"
echo [INFO] Font : "%VICTORY_ARABIC_FONT%"
echo [INFO] Game : "%VICTORY_GAME_DIR%"
echo.

cd /d "%PORT_DIR%"
if exist "%PORT_DIR%\target\release\kelvaroq.exe" (
    "%PORT_DIR%\target\release\kelvaroq.exe" play "%GAME_DIR%\game_scarlett_master.exe"
) else (
    call "%PORT_DIR%\Play-VIctory.cmd" pareto-residency
)

echo.
pause
