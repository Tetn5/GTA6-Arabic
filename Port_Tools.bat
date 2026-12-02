@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"

set "ROOT_DIR=%~dp0"
set "CFG_PATH=%~dp0arabic_paths.cfg"
set "PACK_PATH=%~dp0ar_strings_packed.bin"

:menu
cls
echo ==================================================
echo   GTA VI Arabic - Port Compatibility ^& Tools
echo   أدوات فحص وتحسين البورتات للتوافق مع التعريب
echo   by Tetn_5  ^|  github.com/Tetn5/GTA6-Arabic
echo ==================================================
echo.
echo   [1] Check port compatibility      (فحص توافق البورت مع التعريب)
echo   [2] Patch port PS1 env forwarding (تحسين سكربتات البورت لتمرير التعريب)
echo   [3] Create direct .cmd in port    (إنشاء ملف تشغيل مباشر داخل البورت)
echo   [4] Verify pack ^& font files      (فحص ملفات التعريب والخطوط)
echo   [5] Reset saved paths config      (إعادة ضبط المسارات المحفوظة)
echo   [6] Launch Play_Arabic.bat        (تشغيل التعريب)
echo   [0] Exit                          (خروج)
echo.
set "CH="
set /p "CH=Choose an option [0-6]: "
if "%CH%"=="0" exit /b 0
if "%CH%"=="1" goto do_check
if "%CH%"=="2" goto do_patch
if "%CH%"=="3" goto do_direct_cmd
if "%CH%"=="4" goto do_verify
if "%CH%"=="5" goto do_reset
if "%CH%"=="6" (
    call "%~dp0Play_Arabic.bat"
    exit /b 0
)
goto menu

:get_port
set "PORT_DIR="
set "GAME_DIR="
set "FONT_ID=ibm_plex"
if exist "%CFG_PATH%" (
    for /f "usebackq tokens=1,* delims==" %%A in ("%CFG_PATH%") do (
        if /i "%%A"=="PORT_DIR" set "PORT_DIR=%%B"
        if /i "%%A"=="GAME_DIR" set "GAME_DIR=%%B"
        if /i "%%A"=="FONT_ID" set "FONT_ID=%%B"
    )
)
if not defined PORT_DIR (
    set /p "PORT_DIR=Enter Port folder path: "
)
if not defined PORT_DIR exit /b 1
set "PORT_DIR=!PORT_DIR:"=!"
if not exist "!PORT_DIR!" (
    echo [ERROR] Folder does not exist: "!PORT_DIR!"
    pause
    exit /b 1
)
exit /b 0

:do_check
echo.
call :get_port || goto menu
echo [INFO] Checking port: "!PORT_DIR!"
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$p = '!PORT_DIR!';" ^
  "$launchers = @('Play-VIctory.cmd','target\release\kelvaroq.exe','kelvaroq.exe','scripts\play-d3d12.ps1','scripts\play-foxhound.ps1','scripts\play.ps1','target\release\victory.exe','Launcher.bat');" ^
  "$found = $launchers | Where-Object { Test-Path (Join-Path $p $_) };" ^
  "if ($found) { Write-Host ('[OK] Detected launcher(s): ' + ($found -join ', ')) -ForegroundColor Green } else { Write-Host '[WARN] No standard launcher detected.' -ForegroundColor Yellow };" ^
  "$hookHits = Get-ChildItem -Path $p -Recurse -Include '*.rs','*.ps1','*.cmd','*.exe' -ErrorAction SilentlyContinue | Select-Object -First 250 | Select-String -Pattern 'VICTORY_ARABIC_PACK' -SimpleMatch -ErrorAction SilentlyContinue | Select-Object -First 5;" ^
  "if ($hookHits) { Write-Host '[OK] Arabic runtime hook (VICTORY_ARABIC_PACK) detected in port!' -ForegroundColor Green; $hookHits | ForEach-Object { Write-Host ('     -> ' + $_.Path) } } else { Write-Host '[WARN] VICTORY_ARABIC_PACK not found in port files. The port may need an Arabic-enabled runtime build.' -ForegroundColor Yellow }"
echo.
pause
goto menu

:do_patch
echo.
call :get_port || goto menu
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
goto menu

:do_direct_cmd
echo.
call :get_port || goto menu
set "FONT_FILE=%~dp0fonts\ar_font_ibm_plex.bin"
if /i "!FONT_ID!"=="thmanyah_sans" set "FONT_FILE=%~dp0fonts\ar_font_thmanyah_sans.bin"
if /i "!FONT_ID!"=="thmanyah_serif" set "FONT_FILE=%~dp0fonts\ar_font_thmanyah_serif.bin"
if /i "!FONT_ID!"=="tahoma" set "FONT_FILE=%~dp0fonts\ar_font_tahoma.bin"
if not exist "!FONT_FILE!" set "FONT_FILE=%~dp0ar_font_patch.bin"

set "DIRECT_CMD=!PORT_DIR!\Play_GTA6_Arabic_Direct.cmd"
(
    echo @echo off
    echo setlocal
    echo set "VICTORY_ARABIC_PACK=%PACK_PATH%"
    echo set "VICTORY_ARABIC_FONT=!FONT_FILE!"
    echo set "VICTORY_ARABIC_MODE=hook"
    if defined GAME_DIR echo set "VICTORY_GAME_DIR=!GAME_DIR!"
    echo cd /d "%%~dp0"
    echo if exist "Play-VIctory.cmd" ^(call "Play-VIctory.cmd" pareto-residency ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "target\release\kelvaroq.exe" if defined VICTORY_GAME_DIR ^("target\release\kelvaroq.exe" play "%%VICTORY_GAME_DIR%%\game_scarlett_master.exe" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "scripts\play-d3d12.ps1" if defined VICTORY_GAME_DIR ^(powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\play-d3d12.ps1" -Game "%%VICTORY_GAME_DIR%%" ^& exit /b %%ERRORLEVEL%%^)
    echo echo [INFO] Environment variables set. Launch your port executable now.
    echo pause
) > "!DIRECT_CMD!"
echo [OK] Created: "!DIRECT_CMD!"
echo.
pause
goto menu

:do_verify
echo.
echo [INFO] Checking localization files in "%~dp0"...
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
    if exist "%~dp0%%~F" (
        echo   [OK] %%~F
    ) else (
        echo   [MISSING] %%~F
    )
)
echo.
pause
goto menu

:do_reset
echo.
if exist "%CFG_PATH%" (
    del /q "%CFG_PATH%"
    echo [OK] Deleted saved config: "%CFG_PATH%"
) else (
    echo [INFO] No saved config found.
)
echo.
pause
goto menu
