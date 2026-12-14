param(
    [Parameter(Mandatory=$true)][string]$Action,
    [Parameter(Mandatory=$true)][string]$RootDir,
    [string]$Arg1 = "",
    [string]$Arg2 = ""
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$CfgPath = Join-Path $RootDir "arabic_launcher.cfg"
$VodkaAppCfg = Join-Path $env:APPDATA "app.skuza.vodka\launcher-config.json"
$LocalModsDir = Join-Path $RootDir "mods"
if (-not (Test-Path $LocalModsDir)) {
    $RelCandidate = Join-Path $RootDir "release\GTA6-Arabic-v0.8\mods"
    if (Test-Path $RelCandidate) { $LocalModsDir = $RelCandidate }
}

function Read-Cfg {
    $map = @{}
    if (Test-Path $CfgPath) {
        foreach ($line in Get-Content $CfgPath -Encoding UTF8) {
            if ($line -match '^\s*([^#=]+?)\s*=\s*(.*)$') {
                $map[$matches[1].Trim()] = $matches[2].Trim()
            }
        }
    }
    return $map
}

function Write-Cfg($map) {
    $lines = $map.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Key)=$($_.Value)" }
    Set-Content -LiteralPath $CfgPath -Value $lines -Encoding UTF8
}

function Find-VodkaDir {
    $cfg = Read-Cfg
    if ($cfg["vodka_dir"] -and (Test-Path $cfg["vodka_dir"])) {
        return $cfg["vodka_dir"]
    }
    $candidates = @(
        (Join-Path $RootDir "vodka"),
        "P:\pi agents\Projects\vodka",
        "C:\vodka",
        "D:\vodka",
        (Join-Path $env:USERPROFILE "Desktop\vodka"),
        (Join-Path $env:LOCALAPPDATA "Programs\vodka")
    )
    if (Test-Path $VodkaAppCfg) {
        try {
            $j = Get-Content $VodkaAppCfg -Raw | ConvertFrom-Json
            if ($j.vodkaPath) { $candidates = @($j.vodkaPath) + $candidates }
        } catch {}
    }
    foreach ($c in $candidates) {
        if ($c -and ((Test-Path (Join-Path $c "vodka.exe")) -or (Test-Path (Join-Path $c "target\release\vodka.exe")) -or (Test-Path (Join-Path $c "mods")))) {
            $cfg["vodka_dir"] = $c
            Write-Cfg $cfg
            return $c
        }
    }
    return ""
}

function Pick-FolderDialog($desc) {
    Add-Type -AssemblyName System.Windows.Forms | Out-Null
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = $desc
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        return $dlg.SelectedPath
    }
    return ""
}

function Pick-FileDialog($title, $filter) {
    Add-Type -AssemblyName System.Windows.Forms | Out-Null
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = $title
    $dlg.Filter = $filter
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        return $dlg.FileName
    }
    return ""
}

function Get-VodkaModsDir($vodkaDir) {
    if (Test-Path (Join-Path $vodkaDir "target\release")) {
        $m = Join-Path $vodkaDir "target\release\mods"
    } else {
        $m = Join-Path $vodkaDir "mods"
    }
    if (-not (Test-Path $m)) { New-Item -ItemType Directory -Force -Path $m | Out-Null }
    return $m
}

function Sync-ModFiles($vodkaDir, $mode) {
    $dstMods = Get-VodkaModsDir $vodkaDir
    $dstData = Join-Path $dstMods "arabic_data"
    $srcData = Join-Path $LocalModsDir "arabic_data"
    New-Item -ItemType Directory -Force -Path (Join-Path $dstData "fonts") | Out-Null

    Copy-Item (Join-Path $srcData "ar_strings_packed.bin") (Join-Path $dstData "ar_strings_packed.bin") -Force
    if (Test-Path (Join-Path $srcData "ar_subtitles_only.bin")) {
        Copy-Item (Join-Path $srcData "ar_subtitles_only.bin") (Join-Path $dstData "ar_subtitles_only.bin") -Force
    }
    Copy-Item (Join-Path $srcData "fonts\*.bin") (Join-Path $dstData "fonts\") -Force

    # Keep user's chosen font across sync
    $cfg = Read-Cfg
    $font = if ($cfg["font"]) { $cfg["font"] } else { "ibm_plex" }

    foreach ($ini in @("gta6_arabic_fr.ini", "gta6_arabic_subs.ini")) {
        $srcIni = Join-Path $LocalModsDir $ini
        $dstIni = Join-Path $dstMods $ini
        if (Test-Path $srcIni) {
            $txt = (Get-Content $srcIni -Raw) -replace '(?m)^font\s*=.*',"font = $font"
            Set-Content -LiteralPath $dstIni -Value $txt -NoNewline
        }
    }

    $srcDll = Join-Path $LocalModsDir "gta6_arabic_fr.dll"
    $frDll = Join-Path $dstMods "gta6_arabic_fr.dll"
    $subsDll = Join-Path $dstMods "gta6_arabic_subs.dll"
    $disFr = Join-Path $dstMods "gta6_arabic_fr.dll.disabled"
    $disSubs = Join-Path $dstMods "gta6_arabic_subs.dll.disabled"
    foreach ($f in @($frDll, $subsDll, $disFr, $disSubs)) {
        if (Test-Path $f) { Remove-Item $f -Force }
    }

    if ($mode -eq "subs") {
        Copy-Item $srcDll $subsDll -Force
        Set-VodkaLanguage "en-US"
    } elseif ($mode -eq "disabled") {
        Copy-Item $srcDll $disFr -Force
        Set-VodkaLanguage "en-US"
    } else {
        Copy-Item $srcDll $frDll -Force
        Set-VodkaLanguage "fr-FR"
    }

    $cfg["mode"] = $mode
    $cfg["font"] = $font
    $cfg["vodka_dir"] = $vodkaDir
    Write-Cfg $cfg
}

function Set-VodkaLanguage($lang) {
    if (Test-Path $VodkaAppCfg) {
        try {
            $raw = Get-Content $VodkaAppCfg -Raw
            if ($raw -match '"gameLanguage"\s*:') {
                $raw = [regex]::Replace($raw, '"gameLanguage"\s*:\s*"[^"]*"', "`"gameLanguage`": `"$lang`"")
                Set-Content -LiteralPath $VodkaAppCfg -Value $raw -NoNewline
            }
        } catch {}
    }
}

function Find-SettingsIni($vodkaDir) {
    $candidates = @(
        "P:\larp-data\7952987A\settings.ini",
        (Join-Path $vodkaDir "settings.ini"),
        (Join-Path $vodkaDir "target\release\settings.ini"),
        (Join-Path $env:LOCALAPPDATA "VIctory\settings.ini"),
        (Join-Path $env:APPDATA "app.skuza.vodka\settings.ini")
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return ""
}

switch ($Action) {
    "status" {
        $cfg = Read-Cfg
        $vodka = Find-VodkaDir
        $ver = if (Test-Path (Join-Path $RootDir "version.txt")) { (Get-Content (Join-Path $RootDir "version.txt") -Raw).Trim() } else { "v0.8" }
        $mode = if ($cfg["mode"]) { $cfg["mode"] } else { "full" }
        $font = if ($cfg["font"]) { $cfg["font"] } else { "ibm_plex" }
        Write-Output "VER=$ver"
        Write-Output "VODKA=$vodka"
        Write-Output "MODE=$mode"
        Write-Output "FONT=$font"
    }
    "pick-vodka" {
        $p = Pick-FolderDialog "Select your VODKA folder (contains vodka.exe or mods\)"
        if ($p) {
            $cfg = Read-Cfg
            $cfg["vodka_dir"] = $p
            Write-Cfg $cfg
            $mode = if ($cfg["mode"]) { $cfg["mode"] } else { "full" }
            Sync-ModFiles $p $mode
            Write-Output $p
        }
    }
    "sync" {
        $vodka = Find-VodkaDir
        if (-not $vodka) { throw "VODKA folder not set" }
        $cfg = Read-Cfg
        $mode = if ($Arg1) { $Arg1 } elseif ($cfg["mode"]) { $cfg["mode"] } else { "full" }
        Sync-ModFiles $vodka $mode
        Write-Output "OK:$mode"
    }
    "list-fonts" {
        $fontsDir = Join-Path $LocalModsDir "arabic_data\fonts"
        $i = 1
        foreach ($f in Get-ChildItem $fontsDir -Filter "ar_font_*.bin" | Sort-Object Name) {
            $name = $f.BaseName -replace '^ar_font_',''
            Write-Output "$i|$name"
            $i++
        }
    }
    "set-font" {
        $cfg = Read-Cfg
        $cfg["font"] = $Arg1
        Write-Cfg $cfg
        $vodka = Find-VodkaDir
        if ($vodka) {
            $mode = if ($cfg["mode"]) { $cfg["mode"] } else { "full" }
            Sync-ModFiles $vodka $mode
        }
        Write-Output "FONT_SET=$Arg1"
    }
    "add-font" {
        $file = Pick-FileDialog "Select Arabic Font (.bin LAF1 or .ttf/.otf)" "Font Files (*.bin;*.ttf;*.otf)|*.bin;*.ttf;*.otf"
        if (-not $file) { Write-Output "CANCELLED"; exit 0 }
        $ext = [IO.Path]::GetExtension($file).ToLowerInvariant()
        $stem = ([IO.Path]::GetFileNameWithoutExtension($file) -replace '[^a-zA-Z0-9_]+','_').ToLowerInvariant()
        $stem = $stem -replace '^ar_font_',''
        $fontsDir = Join-Path $LocalModsDir "arabic_data\fonts"
        $outBin = Join-Path $fontsDir "ar_font_$stem.bin"
        if ($ext -eq ".bin") {
            Copy-Item $file $outBin -Force
        } else {
            $builder = Join-Path $RootDir "tools\build_comfort_fonts.py"
            $baseLaf = Join-Path $fontsDir "ar_font_ibm_plex.bin"
            & python $builder --base-laf1 $baseLaf --regular $file --bold $file --out $outBin
            if ($LASTEXITCODE -ne 0) { throw "Failed to build .bin from .ttf (ensure Python + fonttools are installed)" }
        }
        $cfg = Read-Cfg
        $cfg["font"] = $stem
        Write-Cfg $cfg
        $vodka = Find-VodkaDir
        if ($vodka) {
            $mode = if ($cfg["mode"]) { $cfg["mode"] } else { "full" }
            Sync-ModFiles $vodka $mode
        }
        Write-Output "ADDED=$stem"
    }
    "launch" {
        $vodka = Find-VodkaDir
        if (-not $vodka) { throw "VODKA folder not set" }
        $cfg = Read-Cfg
        $mode = if ($cfg["mode"]) { $cfg["mode"] } else { "full" }
        Sync-ModFiles $vodka $mode

        $playCmd = Join-Path $vodka "Play-Vodka.cmd"
        $launcherExe = Join-Path $vodka "vodka-launcher.exe"
        $vodkaExe = if (Test-Path (Join-Path $vodka "target\release\vodka.exe")) { Join-Path $vodka "target\release\vodka.exe" } else { Join-Path $vodka "vodka.exe" }

        if (Test-Path $playCmd) {
            Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$playCmd`"" -WorkingDirectory $vodka
        } elseif (Test-Path $launcherExe) {
            Start-Process -FilePath $launcherExe -WorkingDirectory $vodka
        } elseif (Test-Path $vodkaExe) {
            $gamePath = ""
            if (Test-Path $VodkaAppCfg) {
                try { $gamePath = (Get-Content $VodkaAppCfg -Raw | ConvertFrom-Json).gamePath } catch {}
            }
            if ($gamePath) {
                Start-Process -FilePath $vodkaExe -ArgumentList "run `"$gamePath`"" -WorkingDirectory (Split-Path $vodkaExe)
            } else {
                Start-Process -FilePath (Split-Path $vodkaExe)
            }
        } else {
            throw "Could not find Play-Vodka.cmd, vodka-launcher.exe, or vodka.exe in $vodka"
        }
        Write-Output "LAUNCHED"
    }
    "get-port-settings" {
        $vodka = Find-VodkaDir
        $ini = Find-SettingsIni $vodka
        if (-not $ini) { Write-Output "NO_INI"; exit 0 }
        Write-Output "INI=$ini"
        foreach ($k in @("display_mode","frame_rate","upscaler","upscaler_mode","frame_generation","motion_blur","crowd_density","traffic_density")) {
            $m = Select-String -Path $ini -Pattern "^\s*$k\s*=\s*(.+)$" | Select-Object -First 1
            $v = if ($m) { $m.Matches[0].Groups[1].Value.Trim() } else { "default" }
            Write-Output "$k=$v"
        }
    }
    "set-port-setting" {
        $vodka = Find-VodkaDir
        $ini = Find-SettingsIni $vodka
        if (-not $ini) { throw "settings.ini not found (run the game once first)" }
        $txt = Get-Content $ini -Raw
        if ($txt -match "(?m)^\s*$([regex]::Escape($Arg1))\s*=") {
            $txt = [regex]::Replace($txt, "(?m)^\s*$([regex]::Escape($Arg1))\s*=.*", "$Arg1 = $Arg2")
        } else {
            $txt += "`r`n$Arg1 = $Arg2`r`n"
        }
        Set-Content -LiteralPath $ini -Value $txt -NoNewline
        Write-Output "UPDATED:$Arg1=$Arg2"
    }
    "update" {
        $localVer = if (Test-Path (Join-Path $RootDir "version.txt")) { (Get-Content (Join-Path $RootDir "version.txt") -Raw).Trim() } else { "v0.0" }
        $headers = @{ "User-Agent" = "GTA6-Arabic-Launcher" }
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/Tetn5/GTA6-Arabic/releases/latest" -Headers $headers
        $remoteVer = $rel.tag_name
        $vLocal = [version](($localVer -replace '^v','') -replace '[^0-9.]','')
        $vRemote = [version](($remoteVer -replace '^v','') -replace '[^0-9.]','')
        if ($vRemote -le $vLocal) {
            Write-Output "UP_TO_DATE:$localVer"
            exit 0
        }
        $asset = $rel.assets | Where-Object { $_.name -like "*.zip" } | Select-Object -First 1
        if (-not $asset) { throw "No .zip asset found in release $remoteVer" }
        Write-Output "FOUND_UPDATE:$localVer->$remoteVer|$($asset.browser_download_url)"
        if ($Arg1 -eq "apply") {
            $tmpZip = Join-Path $env:TEMP "gta6_arabic_update.zip"
            $tmpDir = Join-Path $env:TEMP "gta6_arabic_update_dir"
            if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
            Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tmpZip -Headers $headers
            Expand-Archive -Path $tmpZip -DestinationPath $tmpDir -Force
            # Preserve custom fonts
            $customFonts = @()
            $builtIn = @("ar_font_ibm_plex.bin","ar_font_tahoma.bin","ar_font_thmanyah_sans.bin","ar_font_thmanyah_serif.bin")
            $fDir = Join-Path $LocalModsDir "arabic_data\fonts"
            if (Test-Path $fDir) {
                $customFonts = Get-ChildItem $fDir -Filter "*.bin" | Where-Object { $builtIn -notcontains $_.Name }
            }
            Copy-Item "$tmpDir\*" $RootDir -Recurse -Force
            foreach ($cf in $customFonts) {
                Copy-Item $cf.FullName (Join-Path $fDir $cf.Name) -Force
            }
            $remoteVer | Set-Content (Join-Path $RootDir "version.txt") -NoNewline
            $vodka = Find-VodkaDir
            if ($vodka) {
                $cfg = Read-Cfg
                $mode = if ($cfg["mode"]) { $cfg["mode"] } else { "full" }
                Sync-ModFiles $vodka $mode
            }
            Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue
            Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
            Write-Output "UPDATED_TO:$remoteVer"
        }
    }
}
