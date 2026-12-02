@echo off
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"

set "ROOT_DIR=%~dp0"
set "PACK_PATH=%~dp0ar_strings_packed.bin"
set "FONTS_DIR=%~dp0fonts"
set "DEFAULT_FONT_PATH=%~dp0ar_font_patch.bin"
set "PREVIEW_PATH=%~dp0font_preview.png"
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
            goto port_tools
        )
        goto save_cfg
    )
    set "FONT_ID="
)

:ask_font
echo.
echo --------------------------------------------------
echo   Select Arabic Font:
echo     [1] IBM Plex Arabic  (Default - Modern UI)
echo     [2] Thmanyah Sans    (Clean Geometric)
echo     [3] Thmanyah Serif   (Classic Editorial)
echo     [4] Tahoma           (Compact Classic)
echo     [P] Open Font Preview Image (font_preview.png)
echo     [T] Port Compatibility ^& Tools
echo --------------------------------------------------
set "FONT_CHOICE="
set /p "FONT_CHOICE=Enter choice [1-4, P, T] (Default=1): "
if not defined FONT_CHOICE set "FONT_CHOICE=1"

if /i "!FONT_CHOICE!"=="P" (
    call :open_preview
    goto ask_font
)
if /i "!FONT_CHOICE!"=="T" (
    goto port_tools
)
if "!FONT_CHOICE!"=="1" set "FONT_ID=ibm_plex"
if "!FONT_CHOICE!"=="2" set "FONT_ID=thmanyah_sans"
if "!FONT_CHOICE!"=="3" set "FONT_ID=thmanyah_serif"
if "!FONT_CHOICE!"=="4" set "FONT_ID=tahoma"

if not defined FONT_ID (
    echo [ERROR] Invalid choice "!FONT_CHOICE!". Please enter 1, 2, 3, 4, P, or T.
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

:port_tools
cls
echo ==================================================
echo   GTA VI Arabic - Port Compatibility ^& Tools
echo ==================================================
echo   Current Port: !PORT_DIR! (!PORT_TYPE!)
echo.
echo   [1] Check port compatibility (VICTORY_ARABIC_PACK)
echo   [2] Patch port PS1 scripts to forward VICTORY_ARABIC_*
echo   [3] Create direct .cmd launcher inside port folder
echo   [4] Verify localization ^& font files
echo   [5] Reset saved paths (arabic_paths.cfg)
echo   [0] Back to launcher
echo.
set "TOOL_CH="
set /p "TOOL_CH=Choose an option [0-5]: "
if "%TOOL_CH%"=="0" (
    if defined FONT_ID goto save_cfg
    goto ask_font
)
if "%TOOL_CH%"=="1" goto tool_check
if "%TOOL_CH%"=="2" goto tool_patch
if "%TOOL_CH%"=="3" goto tool_direct_cmd
if "%TOOL_CH%"=="4" goto tool_verify
if "%TOOL_CH%"=="5" goto tool_reset
goto port_tools

:tool_check
echo.
echo [INFO] Checking port: "!PORT_DIR!"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$p = '!PORT_DIR!';" ^
  "$launchers = @('Play-VIctory.cmd','target\release\kelvaroq.exe','kelvaroq.exe','scripts\play-d3d12.ps1','scripts\play-foxhound.ps1','scripts\play.ps1','target\release\victory.exe','Launcher.bat');" ^
  "$found = $launchers | Where-Object { Test-Path (Join-Path $p $_) };" ^
  "if ($found) { Write-Host ('[OK] Detected launcher(s): ' + ($found -join ', ')) -ForegroundColor Green } else { Write-Host '[WARN] No standard launcher detected.' -ForegroundColor Yellow };" ^
  "$hookHits = Get-ChildItem -Path $p -Recurse -Include '*.rs','*.ps1','*.cmd','*.exe' -ErrorAction SilentlyContinue | Select-Object -First 250 | Select-String -Pattern 'VICTORY_ARABIC_PACK' -SimpleMatch -ErrorAction SilentlyContinue | Select-Object -First 5;" ^
  "if ($hookHits) { Write-Host '[OK] Arabic runtime hook (VICTORY_ARABIC_PACK) detected in port!' -ForegroundColor Green; $hookHits | ForEach-Object { Write-Host ('     -> ' + $_.Path) } } else { Write-Host '[WARN] VICTORY_ARABIC_PACK not found in port files. This port may need an Arabic-enabled runtime build.' -ForegroundColor Yellow }"
echo.
pause
goto port_tools

:tool_patch
echo.
echo [INFO] Scanning PowerShell launchers in "!PORT_DIR!"...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$p = '!PORT_DIR!';" ^
  "$targets = @('scripts\play.ps1','scripts\play-foxhound.ps1','scripts\play-d3d12.ps1','d3d12\scripts\play-nvidia.ps1');" ^
  "$vars = @('VICTORY_ARABIC_PACK','VICTORY_ARABIC_FONT','VICTORY_ARABIC_MODE','VICTORY_ARABIC_REPORT','VICTORY_ARABIC_INCLUDE_XX');" ^
  "$changed = 0;" ^
  "foreach ($rel in $targets) {" ^
  "  $f = Join-Path $p $rel;" ^
  "  if (-not (Test-Path $f)) { continue };" ^
  "  $txt = Get-Content -Raw -Path $f;" ^
  "  if ($txt -match '\$paths\s*=\s*''VICTORY_' -and $txt -notmatch 'VICTORY_ARABIC_PACK') {" ^
  "    Copy-Item $f ($f + '.bak') -Force;" ^
  "    $add = ($vars | ForEach-Object { \"'$_'\" }) -join ', ';" ^
  "    $newTxt = [regex]::Replace($txt, '(\$paths\s*=\s*[^\r\n]+)', ('$1, ' + $add), 1);" ^
  "    Set-Content -Path $f -Value $newTxt -NoNewline;" ^
  "    Write-Host ('[PATCHED] Added VICTORY_ARABIC_* forwarding to: ' + $rel + ' (backup: .bak)') -ForegroundColor Green;" ^
  "    $changed++;" ^
  "  } elseif ($txt -match 'VICTORY_ARABIC_PACK') {" ^
  "    Write-Host ('[OK] Already forwards VICTORY_ARABIC_*: ' + $rel) -ForegroundColor Cyan;" ^
  "  } else {" ^
  "    Write-Host ('[OK] No env whitelist restriction found in: ' + $rel) -ForegroundColor Gray;" ^
  "  }" ^
  "};" ^
  "if ($changed -eq 0) { Write-Host '[INFO] No scripts needed patching.' }"
echo.
pause
goto port_tools

:tool_direct_cmd
echo.
if not defined FONT_ID set "FONT_ID=ibm_plex"
call :resolve_font
if not defined FONT_PATH set "FONT_PATH=%DEFAULT_FONT_PATH%"
set "DIRECT_CMD=!PORT_DIR!\Play_GTA6_Arabic_Direct.cmd"
(
    echo @echo off
    echo setlocal
    echo set "VICTORY_ARABIC_PACK=%PACK_PATH%"
    echo set "VICTORY_ARABIC_FONT=!FONT_PATH!"
    echo set "VICTORY_ARABIC_MODE=hook"
    echo set "VICTORY_GAME_DIR=!GAME_DIR!"
    echo cd /d "%%~dp0"
    echo if exist "Play-VIctory.cmd" ^(call "Play-VIctory.cmd" pareto-residency ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "target\release\kelvaroq.exe" ^("target\release\kelvaroq.exe" play "%%VICTORY_GAME_DIR%%\game_scarlett_master.exe" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "scripts\play-d3d12.ps1" ^(powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\play-d3d12.ps1" -Game "%%VICTORY_GAME_DIR%%" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "scripts\play-foxhound.ps1" ^(powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\play-foxhound.ps1" -Game "%%VICTORY_GAME_DIR%%" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "scripts\play.ps1" ^(powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\play.ps1" -Game "%%VICTORY_GAME_DIR%%" ^& exit /b %%ERRORLEVEL%%^)
    echo echo [INFO] Environment variables set. Launch your port executable now.
    echo pause
) > "!DIRECT_CMD!"
echo [OK] Created: "!DIRECT_CMD!"
echo.
pause
goto port_tools

:tool_verify
echo.
echo [INFO] Checking localization files in "%ROOT_DIR%"...
for %%F in (
    "ar_strings_packed.bin"
    "ar_font_patch.bin"
    "font_preview.png"
    "Play_Arabic.bat"
    "fonts\ar_font_ibm_plex.bin"
    "fonts\ar_font_thmanyah_sans.bin"
    "fonts\ar_font_thmanyah_serif.bin"
    "fonts\ar_font_tahoma.bin"
) do (
    if exist "%ROOT_DIR%%%~F" (
        echo   [OK] %%~F
    ) else (
        echo   [MISSING] %%~F
    )
)
echo.
pause
goto port_tools

:tool_reset
echo.
if exist "%CFG_PATH%" (
    del /q "%CFG_PATH%"
    set "PORT_DIR="
    set "GAME_DIR="
    set "FONT_ID="
    echo [OK] Deleted saved config: "%CFG_PATH%"
    echo [INFO] Restarting setup...
    pause
    goto ask_port
) else (
    echo [INFO] No saved config found.
)
echo.
pause
goto port_tools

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
    echo [WARN] font_preview.png not found in "%ROOT_DIR%".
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
