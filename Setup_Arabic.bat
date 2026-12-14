@echo off
setlocal EnableDelayedExpansion
title GTA VI Arabic Localization - Launcher (by Tetn_5)
set "ROOT_DIR=%~dp0"
if "%ROOT_DIR:~-1%"=="\" set "ROOT_DIR=%ROOT_DIR:~0,-1%"
set "HELPER=%ROOT_DIR%\tools\launcher_helper.ps1"

if not exist "%HELPER%" (
    echo [ERROR] Missing tools\launcher_helper.ps1
    pause
    exit /b 1
)

:init_check
for /f "tokens=1,* delims==" %%A in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action status -RootDir "%ROOT_DIR%"') do (
    set "ST_%%A=%%B"
)

if "%ST_VODKA%"=="" (
    cls
    echo ==============================================================
    echo   GTA VI Arabic Localization - First Time Setup
    echo ==============================================================
    echo.
    echo   VODKA folder was not detected automatically.
    echo   Please select your VODKA folder in the popup window...
    echo.
    for /f "delims=" %%P in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action pick-vodka -RootDir "%ROOT_DIR%"') do set "ST_VODKA=%%P"
    if "!ST_VODKA!"=="" (
        echo   [WARN] No folder selected. You can set it later from option [6].
        pause
    ) else (
        echo   [OK] Mod installed into: !ST_VODKA!\mods
        timeout /t 2 >nul
    )
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action sync -RootDir "%ROOT_DIR%" >nul 2>&1
)

:main_menu
for /f "tokens=1,* delims==" %%A in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action status -RootDir "%ROOT_DIR%"') do (
    set "ST_%%A=%%B"
)
set "MODE_LABEL=Full Arabic (Menus + Phone + Subtitles)"
if /i "%ST_MODE%"=="subs" set "MODE_LABEL=Subtitles Only (English UI + Arabic Subs)"
if /i "%ST_MODE%"=="disabled" set "MODE_LABEL=Disabled (Original Game)"

cls
echo ==============================================================
echo   GTA VI Arabic Localization Launcher  [%ST_VER%]
echo   By Tetn_5  ^|  github.com/Tetn5/GTA6-Arabic
echo ==============================================================
echo.
echo   VODKA Folder : %ST_VODKA%
echo   Mod Mode     : %MODE_LABEL%
echo   Active Font  : %ST_FONT%
echo.
echo   ------------------------------------------------------------
echo   [1] PLAY GTA VI (Launch VODKA with Arabic Mod)
echo   [2] Switch Localization Mode (Full / Subtitles Only / Off)
echo   [3] Fonts Manager (Change Font / Add Custom Font / Preview)
echo   [4] Port ^& Graphics Settings (FPS, DLSS, Frame Gen, Density)
echo   [5] Check for Updates (GitHub Auto-Updater)
echo   [6] Change VODKA Folder / Re-sync Mod Files
echo   [Q] Quit
echo   ------------------------------------------------------------
echo.
set "CH="
set /p "CH=Choose an option: "

if /i "%CH%"=="1" goto do_launch
if /i "%CH%"=="2" goto menu_mode
if /i "%CH%"=="3" goto menu_fonts
if /i "%CH%"=="4" goto menu_port
if /i "%CH%"=="5" goto do_update
if /i "%CH%"=="6" goto do_pick_vodka
if /i "%CH%"=="Q" exit /b 0
goto main_menu

:do_launch
echo.
echo [INFO] Syncing mod and starting VODKA...
powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action launch -RootDir "%ROOT_DIR%"
if errorlevel 1 (
    echo [ERROR] Could not launch VODKA. Check your VODKA folder in [6].
    pause
) else (
    timeout /t 2 >nul
)
goto main_menu

:menu_mode
cls
echo ==============================================================
echo   Localization Mode
echo ==============================================================
echo   Current Mode: %MODE_LABEL%
echo.
echo   [1] Full Arabic      (Menus, HUD, Phone, Map + Subtitles)
echo   [2] Subtitles Only   (English UI/Menus + Arabic Subtitles)
echo   [3] Disable Mod      (Keep files, temporarily disable Arabic)
echo   [B] Back
echo.
set "MC="
set /p "MC=Select mode: "
if /i "%MC%"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action sync -RootDir "%ROOT_DIR%" -Arg1 full
    echo [OK] Switched to Full Arabic.
    pause
    goto main_menu
)
if /i "%MC%"=="2" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action sync -RootDir "%ROOT_DIR%" -Arg1 subs
    echo [OK] Switched to Arabic Subtitles Only.
    pause
    goto main_menu
)
if /i "%MC%"=="3" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action sync -RootDir "%ROOT_DIR%" -Arg1 disabled
    echo [OK] Arabic Mod disabled.
    pause
    goto main_menu
)
if /i "%MC%"=="B" goto main_menu
goto menu_mode

:menu_fonts
cls
echo ==============================================================
echo   Arabic Fonts Manager  (Active: %ST_FONT%)
echo ==============================================================
echo.
set "F_COUNT=0"
for /f "tokens=1,2 delims=|" %%I in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action list-fonts -RootDir "%ROOT_DIR%"') do (
    set "F_!I!=%%J"
    set "F_COUNT=%%I"
    echo   [%%I] %%J
)
echo.
echo   [A] Add Custom Font (.bin LAF1 or .ttf/.otf)
echo   [P] Open Font Preview Image
echo   [B] Back
echo.
set "FC="
set /p "FC=Select font number or option: "
if /i "%FC%"=="B" goto main_menu
if /i "%FC%"=="P" (
    if exist "%ROOT_DIR%\font_preview.png" start "" "%ROOT_DIR%\font_preview.png"
    goto menu_fonts
)
if /i "%FC%"=="A" (
    echo.
    echo   Select a .bin or .ttf/.otf font file in the popup...
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action add-font -RootDir "%ROOT_DIR%"
    pause
    goto menu_fonts
)
set "SEL_FONT=!F_%FC%!"
if not "%SEL_FONT%"=="" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-font -RootDir "%ROOT_DIR%" -Arg1 "%SEL_FONT%"
    echo [OK] Active font changed to: %SEL_FONT%
    pause
    goto main_menu
)
goto menu_fonts

:menu_port
cls
echo ==============================================================
echo   VODKA Port ^& Graphics Settings
echo ==============================================================
echo.
set "PS_INI="
for /f "tokens=1,* delims==" %%A in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action get-port-settings -RootDir "%ROOT_DIR%"') do (
    set "PS_%%A=%%B"
)
if "%PS_INI%"=="" (
    echo   [INFO] settings.ini not found yet. Launch the game once first.
    pause
    goto main_menu
)
echo   File: %PS_INI%
echo.
echo   [1] Display Mode     : %PS_display_mode%
echo   [2] Frame Rate Cap   : %PS_frame_rate%
echo   [3] Upscaler         : %PS_upscaler% (%PS_upscaler_mode%)
echo   [4] Frame Generation : %PS_frame_generation%
echo   [5] Motion Blur      : %PS_motion_blur%
echo   [6] Crowd Density    : %PS_crowd_density%
echo   [7] Traffic Density  : %PS_traffic_density%
echo   [B] Back
echo.
set "PC="
set /p "PC=Select setting to change: "
if /i "%PC%"=="B" goto main_menu
if "%PC%"=="1" (
    set /p "NV=Enter display_mode (borderless / fullscreen / windowed): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 display_mode -Arg2 "!NV!"
) else if "%PC%"=="2" (
    set /p "NV=Enter frame_rate (30 / 60 / 120 / unlimited): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 frame_rate -Arg2 "!NV!"
) else if "%PC%"=="3" (
    set /p "NV=Enter upscaler (dlss / fsr / xess / off): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 upscaler -Arg2 "!NV!"
    set /p "NM=Enter upscaler_mode (quality / balanced / performance / dlaa): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 upscaler_mode -Arg2 "!NM!"
) else if "%PC%"=="4" (
    set /p "NV=Enter frame_generation (off / 2x / 3x / 4x): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 frame_generation -Arg2 "!NV!"
) else if "%PC%"=="5" (
    set /p "NV=Enter motion_blur (off / on): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 motion_blur -Arg2 "!NV!"
) else if "%PC%"=="6" (
    set /p "NV=Enter crowd_density (e.g. 50%% / 85%% / 100%%): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 crowd_density -Arg2 "!NV!"
) else if "%PC%"=="7" (
    set /p "NV=Enter traffic_density (e.g. 50%% / 85%% / 100%%): "
    powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action set-port-setting -RootDir "%ROOT_DIR%" -Arg1 traffic_density -Arg2 "!NV!"
)
pause
goto menu_port

:do_update
cls
echo ==============================================================
echo   GitHub Auto-Updater (Tetn5/GTA6-Arabic)
echo ==============================================================
echo.
echo   Checking for updates...
set "UPD_RES="
for /f "delims=" %%U in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action update -RootDir "%ROOT_DIR%"') do set "UPD_RES=%%U"
echo   %UPD_RES%
echo %UPD_RES% | findstr /b "FOUND_UPDATE:" >nul
if not errorlevel 1 (
    echo.
    set /p "UY=A new version is available! Download and install now? [Y/N]: "
    if /i "!UY!"=="Y" (
        echo   Downloading and installing update...
        powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action update -RootDir "%ROOT_DIR%" -Arg1 apply
        echo   [OK] Update installed!
    )
)
pause
goto main_menu

:do_pick_vodka
for /f "delims=" %%P in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%HELPER%" -Action pick-vodka -RootDir "%ROOT_DIR%"') do set "NP=%%P"
if not "%NP%"=="" (
    echo [OK] VODKA folder updated and mod synced: %NP%
)
pause
goto main_menu
