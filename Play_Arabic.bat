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
echo   GTA VI Arabic Localization - by Tetn_5
echo   X: @Tetn_5   ^|   GitHub: github.com/Tetn5
echo ==================================================
echo.

if not exist "%PACK_PATH%" (
    echo [ERROR] Missing ar_strings_packed.bin!
    echo Please extract ALL files from the .zip into one folder first.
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
    if exist "%~dp0vodka.exe" set "PORT_DIR=%~dp0"
    if exist "%~dp0vodka-launcher.exe" set "PORT_DIR=%~dp0"
    if exist "%~dp0target\release\vodka.exe" set "PORT_DIR=%~dp0"
    if exist "%~dp0launcher\src-tauri\tauri.conf.json" set "PORT_DIR=%~dp0"
    if exist "%~dp0.larp-root" set "PORT_DIR=%~dp0"
    if exist "%~dp0Play-SeriesX.cmd" set "PORT_DIR=%~dp0"
    if exist "%~dp0target\release\larp.exe" set "PORT_DIR=%~dp0"
)

:ask_port
if not defined PORT_DIR (
    echo [Step 1/3] Select your Port folder in the popup window...
    call :pick_folder "Step 1/3: Select your GTA VI Port folder" PORT_DIR
)
if not defined PORT_DIR (
    set /p "PORT_DIR=Or paste Port folder path here: "
)
if not defined PORT_DIR goto ask_port
set "PORT_DIR=!PORT_DIR:"=!"
call :detect_port
if not defined PORT_TYPE (
    echo [ERROR] This folder does not look like a GTA VI Port:
    echo   "!PORT_DIR!"
    echo Please select the folder containing vodka.exe, larp.exe, Play-VIctory.cmd, kelvaroq.exe, or Launcher.bat.
    echo.
    set "PORT_DIR="
    goto ask_port
)
echo [OK] Port detected: !PORT_TYPE!
echo.

:ask_game
if not defined GAME_DIR (
    echo [Step 2/3] Select your GTA VI Game folder in the popup window...
    call :pick_folder "Step 2/3: Select your GTA VI Game folder" GAME_DIR
)
if not defined GAME_DIR (
    set /p "GAME_DIR=Or paste GTA VI Game folder path here: "
)
if not defined GAME_DIR goto ask_game
set "GAME_DIR=!GAME_DIR:"=!"
if not exist "!GAME_DIR!" (
    echo [ERROR] Folder does not exist: "!GAME_DIR!"
    set "GAME_DIR="
    goto ask_game
)
if not exist "!GAME_DIR!\game_scarlett_master.exe" if not exist "!GAME_DIR!\data.rpf" (
    echo [WARN] Could not find game_scarlett_master.exe or data.rpf in:
    echo   "!GAME_DIR!"
    set "USE_ANYWAY="
    set /p "USE_ANYWAY=Use this folder anyway? [Y/N] (Default=N): "
    if /i not "!USE_ANYWAY!"=="Y" (
        set "GAME_DIR="
        goto ask_game
    )
)
echo [OK] Game folder set!
echo.

if defined FONT_ID (
    call :resolve_font
    if defined FONT_PATH (
        echo   Port : !PORT_TYPE!
        echo   Font : !FONT_LABEL!
        echo.
        set "LAUNCH_OPT="
        set /p "LAUNCH_OPT=Press [Enter] to PLAY, or [F] Change Font / [P] Preview / [S] Settings: "
        if /i "!LAUNCH_OPT!"=="P" (
            call :open_preview
            set "FONT_ID="
            goto ask_font
        )
        if /i "!LAUNCH_OPT!"=="F" (
            set "FONT_ID="
            goto ask_font
        )
        if /i "!LAUNCH_OPT!"=="S" (
            goto port_tools
        )
        goto save_cfg
    )
    set "FONT_ID="
)

:ask_font
echo.
echo --------------------------------------------------
echo   [Step 3/3] Choose Your Arabic Font:
echo     [1] IBM Plex Arabic  (Default - Clear ^& Modern)
echo     [2] Thmanyah Sans    (Clean ^& Smooth)
echo     [3] Thmanyah Serif   (Classic Movie Style)
echo     [4] Tahoma           (Classic Game Font)
echo.
echo     [P] Preview Fonts Image (See how each font looks)
echo     [S] Settings ^& Port Tools
echo --------------------------------------------------
set "FONT_CHOICE="
set /p "FONT_CHOICE=Enter choice [1-4, P, S] (Press Enter for 1): "
if not defined FONT_CHOICE set "FONT_CHOICE=1"

if /i "!FONT_CHOICE!"=="P" (
    call :open_preview
    goto ask_font
)
if /i "!FONT_CHOICE!"=="S" (
    goto port_tools
)
if "!FONT_CHOICE!"=="1" set "FONT_ID=ibm_plex"
if "!FONT_CHOICE!"=="2" set "FONT_ID=thmanyah_sans"
if "!FONT_CHOICE!"=="3" set "FONT_ID=thmanyah_serif"
if "!FONT_CHOICE!"=="4" set "FONT_ID=tahoma"

if not defined FONT_ID (
    echo [ERROR] Invalid choice "!FONT_CHOICE!". Please enter 1, 2, 3, 4, P, or S.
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

call :ensure_port_patched

echo.
echo [INFO] Starting GTA VI with Arabic localization...
echo [INFO] Port : !PORT_TYPE!
echo [INFO] Font : !FONT_LABEL!
echo [INFO] Game : "!VICTORY_GAME_DIR!"
echo.

cd /d "!PORT_DIR!"
if /i "!PORT_TYPE!"=="Kelvaroq" (
    if exist "!PORT_DIR!\target\release\kelvaroq.exe" (
        "!PORT_DIR!\target\release\kelvaroq.exe" play "!GAME_DIR!\game_scarlett_master.exe"
    ) else (
        "!PORT_DIR!\kelvaroq.exe" play "!GAME_DIR!\game_scarlett_master.exe"
    )
) else if /i "!PORT_TYPE!"=="VODKA" (
    call :configure_larp_env
    if exist "!PORT_DIR!\Play-Vodka.cmd" (
        call "!PORT_DIR!\Play-Vodka.cmd"
    ) else if exist "!PORT_DIR!\Play-SeriesX.cmd" (
        call "!PORT_DIR!\Play-SeriesX.cmd"
    ) else if exist "!PORT_DIR!\Play-SeriesS.cmd" (
        call "!PORT_DIR!\Play-SeriesS.cmd"
    ) else if exist "!PORT_DIR!\vodka-launcher.exe" (
        "!PORT_DIR!\vodka-launcher.exe"
    ) else if exist "!PORT_DIR!\target\release\vodka.exe" (
        "!PORT_DIR!\target\release\vodka.exe" run "!GAME_DIR!\game_scarlett_master.exe" --execute
    ) else if exist "!PORT_DIR!\target\x86_64-pc-windows-msvc\release\vodka.exe" (
        "!PORT_DIR!\target\x86_64-pc-windows-msvc\release\vodka.exe" run "!GAME_DIR!\game_scarlett_master.exe" --execute
    ) else if exist "!PORT_DIR!\dist\vodka-win64\vodka.exe" (
        "!PORT_DIR!\dist\vodka-win64\vodka.exe" run "!GAME_DIR!\game_scarlett_master.exe" --execute
    ) else (
        "!PORT_DIR!\vodka.exe" run "!GAME_DIR!\game_scarlett_master.exe" --execute
    )
) else if /i "!PORT_TYPE!"=="LarpCity" (
    call :configure_larp_env
    if exist "!PORT_DIR!\Play-SeriesX.cmd" (
        call "!PORT_DIR!\Play-SeriesX.cmd"
    ) else if exist "!PORT_DIR!\Play-SeriesS.cmd" (
        call "!PORT_DIR!\Play-SeriesS.cmd"
    ) else if exist "!PORT_DIR!\target\release\larp.exe" (
        "!PORT_DIR!\target\release\larp.exe" run "!GAME_DIR!\game_scarlett_master.exe" --execute
    ) else (
        "!PORT_DIR!\larp.exe" run "!GAME_DIR!\game_scarlett_master.exe" --execute
    )
) else if /i "!PORT_TYPE!"=="VIctory (CMD)" (
    call "!PORT_DIR!\Play-VIctory.cmd" pareto-residency
) else if /i "!PORT_TYPE!"=="Foxhound (PS1)" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "!PORT_DIR!\scripts\play-foxhound.ps1" -Game "!GAME_DIR!"
) else if /i "!PORT_TYPE!"=="Mandy/Leonida (D3D12)" (
    set "EXTRA_D3D12_ARGS="
    call :has_shader_cache "%LOCALAPPDATA%\Leonida\d3d12\cache-2\shaders"
    if "!SHADER_CACHED!"=="1" (
        echo [INFO] Shader cache detected - skipping shader precompile!
        set "EXTRA_D3D12_ARGS=-NoPrecompile"
    ) else (
        echo [INFO] First launch: compiling shaders into cache ^(future launches will skip this^)...
    )
    powershell -NoProfile -ExecutionPolicy Bypass -File "!PORT_DIR!\scripts\play-d3d12.ps1" -Game "!GAME_DIR!" !EXTRA_D3D12_ARGS!
) else if /i "!PORT_TYPE!"=="Leonida/VIctory (PS1)" (
    call :has_shader_cache "%LOCALAPPDATA%\VIctory\cache\shaders"
    if "!SHADER_CACHED!"=="1" (
        echo [INFO] Shader cache detected - using existing cache!
        set "VICTORY_PRELOAD=0"
    )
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
echo   GTA VI Arabic - Settings ^& Port Tools
echo ==================================================
echo   Current Port: !PORT_DIR! (!PORT_TYPE!)
echo.
echo   [1] Check if this Port supports Arabic
echo   [2] Fix/Optimize Port scripts for Arabic
echo   [3] Create a direct shortcut inside Port folder
echo   [4] Verify localization ^& font files
echo   [5] Change saved Port / Game folders
echo   [0] Back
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
set "TMP_PS1=%TEMP%\gta6_ar_check.ps1"
(
    echo param^($p^)
    echo $launchers = @^('Play-Vodka.cmd','vodka.exe','vodka-launcher.exe','target\release\vodka.exe','Play-VIctory.cmd','Play-SeriesX.cmd','Play-SeriesS.cmd','target\release\larp.exe','.larp-root','target\release\kelvaroq.exe','kelvaroq.exe','scripts\play-d3d12.ps1','scripts\play-foxhound.ps1','scripts\play.ps1','target\release\victory.exe','Launcher.bat'^)
    echo $found = $launchers ^| Where-Object { Test-Path ^(Join-Path $p $_^) }
    echo if ^($found^) { Write-Host ^('[OK] Detected launcher^(s^): ' + ^($found -join ', '^)^) -ForegroundColor Green } else { Write-Host '[WARN] No standard launcher detected.' -ForegroundColor Yellow }
    echo $hookHits = Get-ChildItem -Path $p -Recurse -Include '*.rs','*.ps1','*.cmd','*.exe' -ErrorAction SilentlyContinue ^| Select-Object -First 250 ^| Select-String -Pattern 'VICTORY_ARABIC_PACK' -SimpleMatch -ErrorAction SilentlyContinue ^| Select-Object -First 5
    echo if ^($hookHits^) { Write-Host '[OK] Arabic runtime hook detected in this port!' -ForegroundColor Green } else { Write-Host '[WARN] Arabic runtime hook not found in this port.' -ForegroundColor Yellow }
) > "%TMP_PS1%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TMP_PS1%" "!PORT_DIR!"
del /q "%TMP_PS1%" >nul 2>nul
echo.
pause
goto port_tools

:tool_patch
echo.
echo [INFO] Checking and optimizing Port in "!PORT_DIR!"...
if exist "%~dp0tools\patch_port.ps1" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\patch_port.ps1" -PortDir "!PORT_DIR!" -ToolsDir "%~dp0tools"
) else (
    echo [WARN] tools\patch_port.ps1 not found.
)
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
    echo set "LARP_GAME_DIR=!GAME_DIR!"
    echo cd /d "%%~dp0"
    echo if exist "shader-replace" set "LARP_SHADER_REPLACE=%%~dp0shader-replace"
    echo if not defined LARP_SHADER_REPLACE if exist "target\shader-replace" set "LARP_SHADER_REPLACE=%%~dp0target\shader-replace"
    echo if exist "dlss\nvngx_dlss.dll" set "LARP_DLSS_PATH=%%~dp0dlss"
    echo if exist "streamline\sl.interposer.dll" set "LARP_STREAMLINE_DIR=%%~dp0streamline"
    echo if exist "fsr\amd_fidelityfx_loader_dx12.dll" set "LARP_FSR_PATH=%%~dp0fsr"
    echo if exist "xess\libxess.dll" set "LARP_XESS_PATH=%%~dp0xess"
    echo if exist "SDL3.dll" set "LARP_SDL_PATH=%%~dp0"
    echo if exist "Play-Vodka.cmd" ^(call "Play-Vodka.cmd" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "Play-VIctory.cmd" ^(call "Play-VIctory.cmd" pareto-residency ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "Play-SeriesX.cmd" ^(call "Play-SeriesX.cmd" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "vodka-launcher.exe" ^("vodka-launcher.exe" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "target\release\vodka.exe" ^("target\release\vodka.exe" run "%%VICTORY_GAME_DIR%%\game_scarlett_master.exe" --execute ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "vodka.exe" ^("vodka.exe" run "%%VICTORY_GAME_DIR%%\game_scarlett_master.exe" --execute ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "target\release\larp.exe" ^("target\release\larp.exe" run "%%VICTORY_GAME_DIR%%\game_scarlett_master.exe" --execute ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "target\release\kelvaroq.exe" ^("target\release\kelvaroq.exe" play "%%VICTORY_GAME_DIR%%\game_scarlett_master.exe" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "scripts\play-d3d12.ps1" ^(powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\play-d3d12.ps1" -Game "%%VICTORY_GAME_DIR%%" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "scripts\play-foxhound.ps1" ^(powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\play-foxhound.ps1" -Game "%%VICTORY_GAME_DIR%%" ^& exit /b %%ERRORLEVEL%%^)
    echo if exist "scripts\play.ps1" ^(powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\play.ps1" -Game "%%VICTORY_GAME_DIR%%" ^& exit /b %%ERRORLEVEL%%^)
    echo echo [INFO] Environment variables set. Launch your port executable now.
    echo pause
) > "!DIRECT_CMD!"
echo [OK] Created shortcut script: "!DIRECT_CMD!"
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
if exist "%CFG_PATH%" del /q "%CFG_PATH%"
set "PORT_DIR="
set "GAME_DIR="
set "FONT_ID="
echo [OK] Saved folders cleared. Restarting setup...
echo.
goto ask_port

:pick_folder
set "%~2="
set "TMP_PICK=%TEMP%\gta6_ar_pick.ps1"
(
    echo param^($desc^)
    echo Add-Type -AssemblyName System.Windows.Forms
    echo $d = New-Object System.Windows.Forms.FolderBrowserDialog
    echo $d.Description = $desc
    echo $d.ShowNewFolderButton = $false
    echo if ^($d.ShowDialog^(^) -eq [System.Windows.Forms.DialogResult]::OK^) { Write-Output $d.SelectedPath }
) > "%TMP_PICK%"
for /f "usebackq delims=" %%I in (`powershell -NoProfile -STA -ExecutionPolicy Bypass -File "%TMP_PICK%" "%~1"`) do (
    set "%~2=%%I"
)
del /q "%TMP_PICK%" >nul 2>nul
exit /b 0

:has_shader_cache
set "SHADER_CACHED=0"
if not exist "%~1" exit /b 0
for /f "delims=" %%C in ('dir /b "%~1" 2^>nul') do (
    set "SHADER_CACHED=1"
    exit /b 0
)
exit /b 0

:ensure_port_patched
if not exist "%~dp0tools\patch_port.ps1" exit /b 0
set "NEEDS_SYNC=0"
if exist "!PORT_DIR!\crates\larp-hle\src\modules\mod.rs" (
    if not exist "!PORT_DIR!\crates\larp-hle\src\modules\arabic.rs" set "NEEDS_SYNC=1"
    findstr /m /c:"maybe_patch_stream" "!PORT_DIR!\crates\larp-hle\src\modules\dstorage.rs" >nul 2>nul || set "NEEDS_SYNC=1"
    findstr /m /c:"arabic::init_from_env" "!PORT_DIR!\apps\larp\src\run.rs" >nul 2>nul || set "NEEDS_SYNC=1"
    if /i "!PORT_TYPE!"=="VODKA" (
        if not exist "!PORT_DIR!\target\release\vodka.exe" if not exist "!PORT_DIR!\vodka.exe" set "NEEDS_SYNC=1"
        if exist "!PORT_DIR!\target\release\vodka.exe" if not exist "!PORT_DIR!\target\release\D3D12\D3D12Core.dll" set "NEEDS_SYNC=1"
    )
    if /i "!PORT_TYPE!"=="LarpCity" (
        if not exist "!PORT_DIR!\target\release\larp.exe" if not exist "!PORT_DIR!\larp.exe" set "NEEDS_SYNC=1"
    )
)
if exist "!PORT_DIR!\d3d12\crates\leonida-hle\src\modules\mod.rs" (
    if not exist "!PORT_DIR!\d3d12\crates\leonida-hle\src\modules\arabic.rs" set "NEEDS_SYNC=1"
    findstr /m /c:"maybe_patch_stream" "!PORT_DIR!\d3d12\crates\leonida-hle\src\modules\dstorage.rs" >nul 2>nul || set "NEEDS_SYNC=1"
    findstr /m /c:"arabic::init_from_env" "!PORT_DIR!\d3d12\apps\leonida\src\run.rs" >nul 2>nul || set "NEEDS_SYNC=1"
)
if "!NEEDS_SYNC!"=="1" (
    echo.
    echo [INFO] Port needs Arabic hook sync ^(new install or port updated^)...
    powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\patch_port.ps1" -PortDir "!PORT_DIR!" -ToolsDir "%~dp0tools"
)
exit /b 0

:configure_larp_env
if not defined LARP_GAME_DIR set "LARP_GAME_DIR=!GAME_DIR!"
if not defined LARP_SHADER_REPLACE if exist "!PORT_DIR!\shader-replace" set "LARP_SHADER_REPLACE=!PORT_DIR!\shader-replace"
if not defined LARP_SHADER_REPLACE if exist "!PORT_DIR!\target\shader-replace" set "LARP_SHADER_REPLACE=!PORT_DIR!\target\shader-replace"
if not defined LARP_DLSS_PATH if exist "!PORT_DIR!\dlss\nvngx_dlss.dll" set "LARP_DLSS_PATH=!PORT_DIR!\dlss"
if not defined LARP_DLSS_PATH if exist "!PORT_DIR!\target\release\dlss\nvngx_dlss.dll" set "LARP_DLSS_PATH=!PORT_DIR!\target\release\dlss"
if not defined LARP_STREAMLINE_DIR if exist "!PORT_DIR!\streamline\sl.interposer.dll" set "LARP_STREAMLINE_DIR=!PORT_DIR!\streamline"
if not defined LARP_STREAMLINE_DIR if exist "!PORT_DIR!\target\release\streamline\sl.interposer.dll" set "LARP_STREAMLINE_DIR=!PORT_DIR!\target\release\streamline"
if not defined LARP_FSR_PATH if exist "!PORT_DIR!\fsr\amd_fidelityfx_loader_dx12.dll" set "LARP_FSR_PATH=!PORT_DIR!\fsr"
if not defined LARP_XESS_PATH if exist "!PORT_DIR!\xess\libxess.dll" set "LARP_XESS_PATH=!PORT_DIR!\xess"
if not defined LARP_SDL_PATH if exist "!PORT_DIR!\SDL3.dll" set "LARP_SDL_PATH=!PORT_DIR!"
set "NV_CHECK_EXE="
if exist "!PORT_DIR!\target\release\vodka.exe" set "NV_CHECK_EXE=!PORT_DIR!\target\release\vodka.exe"
if not defined NV_CHECK_EXE if exist "!PORT_DIR!\vodka.exe" set "NV_CHECK_EXE=!PORT_DIR!\vodka.exe"
if not defined NV_CHECK_EXE if exist "!PORT_DIR!\target\release\larp.exe" set "NV_CHECK_EXE=!PORT_DIR!\target\release\larp.exe"
if defined NV_CHECK_EXE (
    "!NV_CHECK_EXE!" nvprofile >nul 2>nul
    if "!ERRORLEVEL!"=="2" (
        echo [SETUP] Applying one-time NVIDIA Shader Heap driver profile ^(accept UAC prompt^)...
        powershell -NoProfile -ExecutionPolicy Bypass -Command "$p = Start-Process -FilePath $env:NV_CHECK_EXE -ArgumentList 'nvprofile' -WorkingDirectory $env:PORT_DIR -Verb RunAs -Wait -PassThru; exit $p.ExitCode"
    )
)
exit /b 0

:detect_port
set "PORT_TYPE="
call :detect_port_in "!PORT_DIR!"
if defined PORT_TYPE exit /b 0
for %%P in ("!PORT_DIR!\..") do set "PARENT_DIR=%%~fP"
call :detect_port_in "!PARENT_DIR!"
if defined PORT_TYPE (
    set "PORT_DIR=!PARENT_DIR!"
    exit /b 0
)
for %%P in ("!PORT_DIR!\..\..") do set "PARENT_DIR=%%~fP"
call :detect_port_in "!PARENT_DIR!"
if defined PORT_TYPE (
    set "PORT_DIR=!PARENT_DIR!"
    exit /b 0
)
exit /b 0

:detect_port_in
set "CHK_DIR=%~1"
if not defined CHK_DIR exit /b 0
if "!CHK_DIR:~-1!"=="\" set "CHK_DIR=!CHK_DIR:~0,-1!"
if exist "!CHK_DIR!\target\release\kelvaroq.exe" (set "PORT_TYPE=Kelvaroq" & exit /b 0)
if exist "!CHK_DIR!\kelvaroq.exe" (set "PORT_TYPE=Kelvaroq" & exit /b 0)
if exist "!CHK_DIR!\Play-Vodka.cmd" (set "PORT_TYPE=VODKA" & exit /b 0)
if exist "!CHK_DIR!\vodka.exe" (set "PORT_TYPE=VODKA" & exit /b 0)
if exist "!CHK_DIR!\vodka-launcher.exe" (set "PORT_TYPE=VODKA" & exit /b 0)
if exist "!CHK_DIR!\target\release\vodka.exe" (set "PORT_TYPE=VODKA" & exit /b 0)
if exist "!CHK_DIR!\target\x86_64-pc-windows-msvc\release\vodka.exe" (set "PORT_TYPE=VODKA" & exit /b 0)
if exist "!CHK_DIR!\dist\vodka-win64\vodka.exe" (set "PORT_TYPE=VODKA" & exit /b 0)
if exist "!CHK_DIR!\launcher\src-tauri\tauri.conf.json" (set "PORT_TYPE=VODKA" & exit /b 0)
if exist "!CHK_DIR!\.larp-root" (set "PORT_TYPE=LarpCity" & exit /b 0)
if exist "!CHK_DIR!\Play-SeriesX.cmd" (set "PORT_TYPE=LarpCity" & exit /b 0)
if exist "!CHK_DIR!\Play-SeriesS.cmd" (set "PORT_TYPE=LarpCity" & exit /b 0)
if exist "!CHK_DIR!\target\release\larp.exe" (set "PORT_TYPE=LarpCity" & exit /b 0)
if exist "!CHK_DIR!\larp.exe" (set "PORT_TYPE=LarpCity" & exit /b 0)
if exist "!CHK_DIR!\Play-VIctory.cmd" (set "PORT_TYPE=VIctory (CMD)" & exit /b 0)
if exist "!CHK_DIR!\scripts\play-d3d12.ps1" (set "PORT_TYPE=Mandy/Leonida (D3D12)" & exit /b 0)
if exist "!CHK_DIR!\scripts\play-foxhound.ps1" (set "PORT_TYPE=Foxhound (PS1)" & exit /b 0)
if exist "!CHK_DIR!\scripts\play.ps1" (set "PORT_TYPE=Leonida/VIctory (PS1)" & exit /b 0)
if exist "!CHK_DIR!\target\release\victory.exe" (set "PORT_TYPE=VIctory (EXE)" & exit /b 0)
if exist "!CHK_DIR!\victory.exe" (set "PORT_TYPE=VIctory (EXE)" & exit /b 0)
if exist "!CHK_DIR!\Launcher.bat" (set "PORT_TYPE=Leonida Launcher" & exit /b 0)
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
