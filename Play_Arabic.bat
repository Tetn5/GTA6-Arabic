@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"

set "PACK_PATH=%~dp0ar_strings_packed.bin"
set "FONTS_DIR=%~dp0fonts"
set "DEFAULT_FONT_PATH=%~dp0ar_font_patch.bin"
set "PREVIEW_PATH=%~dp0font_preview.png"
set "TOOLS_PATH=%~dp0Port_Tools.bat"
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

set "PORT_DIR="
set "GAME_DIR="
set "FONT_ID="

if exist "%CFG_PATH%" (
    for /f "usebackq tokens=1,* delims==" %%A in ("%CFG_PATH%") do (
        if /i "%%A"=="PORT_DIR" set "PORT_DIR=%%B"
        if /i "%%A"=="GAME_DIR" set "GAME_DIR=%%B"
        if /i "%%A"=="FONT_ID" set "FONT_ID=%%B"
    )
)

if not defined PORT_DIR (
    if exist "%~dp0Play-VIctory.cmd" set "PORT_DIR=%~dp0"
    if exist "%~dp0target\release\kelvaroq.exe" set "PORT_DIR=%~dp0"
    if exist "%~dp0kelvaroq.exe" set "PORT_DIR=%~dp0"
    if exist "%~dp0target\release\victory.exe" set "PORT_DIR=%~dp0"
    if exist "%~dp0victory.exe" set "PORT_DIR=%~dp0"
    if exist "%~dp0scripts\play-d3d12.ps1" set "PORT_DIR=%~dp0"
    if exist "%~dp0scripts\play-foxhound.ps1" set "PORT_DIR=%~dp0"
    if exist "%~dp0scripts\play.ps1" set "PORT_DIR=%~dp0"
    if exist "%~dp0Launcher.bat" set "PORT_DIR=%~dp0"
)

:ask_port
if not defined PORT_DIR (
    set /p "PORT_DIR=Enter your Port folder path (VIctory / Kelvaroq / Mandy / Leonida): "
)
if not defined PORT_DIR goto ask_port
set "PORT_DIR=!PORT_DIR:"=!"
call :detect_port
if not defined PORT_TYPE (
    echo [ERROR] No supported Port launcher found in:
    echo   "!PORT_DIR!"
    echo Supported: VIctory, Kelvaroq, Mandy/Leonida, Foxhound.
    set "PORT_DIR="
    goto ask_port
)

:ask_game
if not defined GAME_DIR (
    set /p "GAME_DIR=Enter your GTA VI game folder path: "
)
if not defined GAME_DIR goto ask_game
set "GAME_DIR=!GAME_DIR:"=!"
if not exist "!GAME_DIR!" (
    echo [ERROR] Game folder does not exist: "!GAME_DIR!"
    set "GAME_DIR="
    goto ask_game
)

if defined FONT_ID (
    call :resolve_font
    if defined FONT_PATH (
        echo [INFO] Port        : !PORT_TYPE!
        echo [INFO] Current Font: !FONT_LABEL!
        set "LAUNCH_OPT="
        set /p "LAUNCH_OPT=Press [Enter] to launch, [F] change font, [P] preview, [T] port tools: "
        if /i "!LAUNCH_OPT!"=="P" (
            call :open_preview
            set "FONT_ID="
            goto ask_font
        )
        if /i "!LAUNCH_OPT!"=="F" (
            set "FONT_ID="
            goto ask_font
        )
        if /i "!LAUNCH_OPT!"=="T" (
            if exist "%TOOLS_PATH%" (
                call "%TOOLS_PATH%"
                exit /b 0
            )
            echo [WARN] Port_Tools.bat not found.
        )
        goto save_cfg
    )
    set "FONT_ID="
)

:ask_font
echo.
echo --------------------------------------------------
echo   Select Arabic Font / اختر خط الترجمة:
echo     [1] IBM Plex Arabic  (Default / الافتراضي)
echo     [2] Thmanyah Sans    (خط ثمانية)
echo     [3] Thmanyah Serif   (ثمانية سيريف)
echo     [4] Tahoma           (تاهوما الكلاسيكي)
echo     [P] Preview fonts    (عرض صورة معاينة الخطوط)
echo --------------------------------------------------
set "FONT_CHOICE="
set /p "FONT_CHOICE=Enter choice [1-4, P] (Default=1): "
if not defined FONT_CHOICE set "FONT_CHOICE=1"

if /i "!FONT_CHOICE!"=="P" (
    call :open_preview
    goto ask_font
)
if "!FONT_CHOICE!"=="1" set "FONT_ID=ibm_plex"
if "!FONT_CHOICE!"=="2" set "FONT_ID=thmanyah_sans"
if "!FONT_CHOICE!"=="3" set "FONT_ID=thmanyah_serif"
if "!FONT_CHOICE!"=="4" set "FONT_ID=tahoma"

if not defined FONT_ID (
    echo [ERROR] Invalid choice "!FONT_CHOICE!". Please enter 1, 2, 3, 4, or P.
    goto ask_font
)

call :resolve_font
if not defined FONT_PATH (
    echo [ERROR] Font file not found for "!FONT_ID!".
    set "FONT_ID="
    goto ask_font
)

:save_cfg
(
    echo PORT_DIR=!PORT_DIR!
    echo GAME_DIR=!GAME_DIR!
    echo FONT_ID=!FONT_ID!
) > "%CFG_PATH%"

set "VICTORY_GAME_DIR=!GAME_DIR!"
set "VICTORY_ARABIC_PACK=%PACK_PATH%"
set "VICTORY_ARABIC_FONT=!FONT_PATH!"
set "VICTORY_ARABIC_MODE=hook"

echo.
echo [INFO] Launching with Arabic localization...
echo [INFO] Port : !PORT_TYPE!
echo [INFO] Pack : "%VICTORY_ARABIC_PACK%"
echo [INFO] Font : !FONT_LABEL! ("%VICTORY_ARABIC_FONT%")
echo [INFO] Game : "%VICTORY_GAME_DIR%"
echo.

cd /d "!PORT_DIR!"
if /i "!PORT_TYPE!"=="Kelvaroq" (
    if exist "!PORT_DIR!\target\release\kelvaroq.exe" (
        "!PORT_DIR!\target\release\kelvaroq.exe" play "!GAME_DIR!\game_scarlett_master.exe"
    ) else (
        "!PORT_DIR!\kelvaroq.exe" play "!GAME_DIR!\game_scarlett_master.exe"
    )
) else if /i "!PORT_TYPE!"=="VIctory (CMD)" (
    call "!PORT_DIR!\Play-VIctory.cmd" pareto-residency
) else if /i "!PORT_TYPE!"=="Foxhound (PS1)" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "!PORT_DIR!\scripts\play-foxhound.ps1" -Game "!GAME_DIR!"
) else if /i "!PORT_TYPE!"=="Mandy/Leonida (D3D12)" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "!PORT_DIR!\scripts\play-d3d12.ps1" -Game "!GAME_DIR!"
) else if /i "!PORT_TYPE!"=="Leonida/VIctory (PS1)" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "!PORT_DIR!\scripts\play.ps1" -Game "!GAME_DIR!"
) else if /i "!PORT_TYPE!"=="VIctory (EXE)" (
    if exist "!PORT_DIR!\target\release\victory.exe" (
        "!PORT_DIR!\target\release\victory.exe" play "!GAME_DIR!\game_scarlett_master.exe"
    ) else (
        "!PORT_DIR!\victory.exe" play "!GAME_DIR!\game_scarlett_master.exe"
    )
) else if /i "!PORT_TYPE!"=="Leonida Launcher" (
    call "!PORT_DIR!\Launcher.bat"
)

echo.
pause
exit /b 0

:detect_port
set "PORT_TYPE="
if exist "!PORT_DIR!\target\release\kelvaroq.exe" set "PORT_TYPE=Kelvaroq" & exit /b 0
if exist "!PORT_DIR!\kelvaroq.exe" set "PORT_TYPE=Kelvaroq" & exit /b 0
if exist "!PORT_DIR!\Play-VIctory.cmd" set "PORT_TYPE=VIctory (CMD)" & exit /b 0
if exist "!PORT_DIR!\scripts\play-d3d12.ps1" set "PORT_TYPE=Mandy/Leonida (D3D12)" & exit /b 0
if exist "!PORT_DIR!\scripts\play-foxhound.ps1" set "PORT_TYPE=Foxhound (PS1)" & exit /b 0
if exist "!PORT_DIR!\scripts\play.ps1" set "PORT_TYPE=Leonida/VIctory (PS1)" & exit /b 0
if exist "!PORT_DIR!\target\release\victory.exe" set "PORT_TYPE=VIctory (EXE)" & exit /b 0
if exist "!PORT_DIR!\victory.exe" set "PORT_TYPE=VIctory (EXE)" & exit /b 0
if exist "!PORT_DIR!\Launcher.bat" set "PORT_TYPE=Leonida Launcher" & exit /b 0
exit /b 0

:open_preview
if exist "%PREVIEW_PATH%" (
    echo [INFO] Opening font preview image...
    start "" "%PREVIEW_PATH%"
) else (
    echo [WARN] font_preview.png not found in "%~dp0".
)
exit /b 0

:resolve_font
set "FONT_PATH="
set "FONT_LABEL="
if /i "!FONT_ID!"=="ibm_plex" (
    if exist "%FONTS_DIR%\ar_font_ibm_plex.bin" set "FONT_PATH=%FONTS_DIR%\ar_font_ibm_plex.bin"
    if not defined FONT_PATH if exist "%DEFAULT_FONT_PATH%" set "FONT_PATH=%DEFAULT_FONT_PATH%"
    set "FONT_LABEL=IBM Plex Arabic"
)
if /i "!FONT_ID!"=="thmanyah_sans" (
    if exist "%FONTS_DIR%\ar_font_thmanyah_sans.bin" set "FONT_PATH=%FONTS_DIR%\ar_font_thmanyah_sans.bin"
    set "FONT_LABEL=Thmanyah Sans"
)
if /i "!FONT_ID!"=="thmanyah_serif" (
    if exist "%FONTS_DIR%\ar_font_thmanyah_serif.bin" set "FONT_PATH=%FONTS_DIR%\ar_font_thmanyah_serif.bin"
    set "FONT_LABEL=Thmanyah Serif"
)
if /i "!FONT_ID!"=="tahoma" (
    if exist "%FONTS_DIR%\ar_font_tahoma.bin" set "FONT_PATH=%FONTS_DIR%\ar_font_tahoma.bin"
    set "FONT_LABEL=Tahoma"
)
exit /b 0
