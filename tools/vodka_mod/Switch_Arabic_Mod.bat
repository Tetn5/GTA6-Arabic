@echo off
setlocal
set "MOD_DIR=%~dp0"
set "INI_FR=%MOD_DIR%gta6_arabic_fr.ini"
set "INI_SUBS=%MOD_DIR%gta6_arabic_subs.ini"
set "SUBS_PKG=%MOD_DIR%..\Arabic_Subtitles_Only_Mod"
set "VODKA_CFG=%APPDATA%\app.skuza.vodka\launcher-config.json"
set "PREVIEW1=%MOD_DIR%arabic_data\font_comfort_comparison.png"
set "PREVIEW2=%MOD_DIR%arabic_data\font_preview.png"

:menu
cls
echo ============================================================
echo   GTA VI VODKA - Arabic Mod ^& Font Switcher
echo ============================================================
if exist "%MOD_DIR%gta6_arabic_fr.dll" echo   Active Mod: [1] FULL ARABIC (French language slot)
if exist "%MOD_DIR%gta6_arabic_subs.dll" echo   Active Mod: [2] ARABIC SUBTITLES ONLY (English UI)
echo.
echo   --- Switch Mod Mode ---
echo   [1] Full Arabic on French  (French = Full Arabic, English = English)
echo   [2] Arabic Subtitles Only  (English UI/Phone/Menus + Arabic Subtitles)
echo.
echo   --- Change Arabic Font ---
echo   [A] Tajawal Comfort  (Recommended - soft, crisp, easy on the eyes)
echo   [B] Cairo Comfort    (Clean geometric rounded, Medium + Bold)
echo   [C] IBM Plex Arabic
echo   [D] Thmanyah Sans
echo   [E] Thmanyah Serif
echo   [F] Tahoma
echo   [P] Open font comparison preview
echo   [Q] Quit
echo.
set /p "CHOICE=Choose an option: "

if /i "%CHOICE%"=="1" goto mode_full
if /i "%CHOICE%"=="2" goto mode_subs
if /i "%CHOICE%"=="A" set "FONT=tajawal_comfort" & goto set_font
if /i "%CHOICE%"=="B" set "FONT=cairo_comfort" & goto set_font
if /i "%CHOICE%"=="C" set "FONT=ibm_plex" & goto set_font
if /i "%CHOICE%"=="D" set "FONT=thmanyah_sans" & goto set_font
if /i "%CHOICE%"=="E" set "FONT=thmanyah_serif" & goto set_font
if /i "%CHOICE%"=="F" set "FONT=tahoma" & goto set_font
if /i "%CHOICE%"=="P" (
    if exist "%PREVIEW1%" start "" "%PREVIEW1%"
    if exist "%PREVIEW2%" start "" "%PREVIEW2%"
    goto menu
)
if /i "%CHOICE%"=="Q" exit /b 0
goto menu

:mode_full
if exist "%MOD_DIR%gta6_arabic_subs.dll" del /f /q "%MOD_DIR%gta6_arabic_subs.dll"
copy /y "%SUBS_PKG%\gta6_arabic_subs.dll" "%MOD_DIR%gta6_arabic_fr.dll" >nul
if exist "%VODKA_CFG%" powershell -NoProfile -Command "$p='%VODKA_CFG%'; $j=Get-Content -Raw -LiteralPath $p; $j=[regex]::Replace($j,'\"gameLanguage\"\s*:\s*\"[^\"]*\"','\"gameLanguage\": \"fr-FR\"'); Set-Content -LiteralPath $p -Value $j -NoNewline"
echo.
echo Switched to: FULL ARABIC (French language slot).
echo VODKA Game Language set to French (fr-FR).
echo IMPORTANT: If VODKA Launcher is already open, close and reopen it (or set Settings -^> Game ^& Paths -^> Game Language = French).
pause
goto menu

:mode_subs
if exist "%MOD_DIR%gta6_arabic_fr.dll" del /f /q "%MOD_DIR%gta6_arabic_fr.dll"
copy /y "%SUBS_PKG%\gta6_arabic_subs.dll" "%MOD_DIR%gta6_arabic_subs.dll" >nul
copy /y "%SUBS_PKG%\gta6_arabic_subs.ini" "%INI_SUBS%" >nul
if exist "%VODKA_CFG%" powershell -NoProfile -Command "$p='%VODKA_CFG%'; $j=Get-Content -Raw -LiteralPath $p; $j=[regex]::Replace($j,'\"gameLanguage\"\s*:\s*\"[^\"]*\"','\"gameLanguage\": \"en-US\"'); Set-Content -LiteralPath $p -Value $j -NoNewline"
echo.
echo Switched to: ARABIC SUBTITLES ONLY (English UI / Menus / Phone).
echo VODKA Game Language set to English (en-US).
echo IMPORTANT: If VODKA Launcher is already open, close and reopen it (or set Settings -^> Game ^& Paths -^> Game Language = English).
pause
goto menu

:set_font
for %%F in ("%INI_FR%" "%INI_SUBS%" "%SUBS_PKG%\gta6_arabic_subs.ini") do (
    if exist %%F powershell -NoProfile -Command "$p=%%F; $c=Get-Content -Raw -LiteralPath $p; $c=[regex]::Replace($c,'(?m)^font\s*=.*','font = %FONT%'); Set-Content -LiteralPath $p -Value $c -NoNewline"
)
echo.
echo Updated font to: %FONT%
echo Restart the game from VODKA Launcher to apply.
pause
goto menu
