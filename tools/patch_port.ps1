param(
    [Parameter(Mandatory = $true)][string]$PortDir,
    [Parameter(Mandatory = $true)][string]$ToolsDir
)

$ErrorActionPreference = "Stop"
$arabicSrc = Join-Path $ToolsDir "arabic_hook.rs"

# 1. Patch PowerShell env whitelists if present
$psTargets = @(
    "scripts\play.ps1",
    "scripts\play-foxhound.ps1",
    "scripts\play-d3d12.ps1",
    "d3d12\scripts\play-nvidia.ps1"
)
$vars = @("VICTORY_ARABIC_PACK", "VICTORY_ARABIC_FONT", "VICTORY_ARABIC_MODE", "VICTORY_ARABIC_REPORT", "VICTORY_ARABIC_INCLUDE_XX")
foreach ($rel in $psTargets) {
    $f = Join-Path $PortDir $rel
    if (-not (Test-Path $f)) { continue }
    $txt = Get-Content -Raw -Path $f
    if ($txt -match '\$paths\s*=\s*''VICTORY_' -and $txt -notmatch 'VICTORY_ARABIC_PACK') {
        Copy-Item $f ($f + ".bak") -Force
        $add = ($vars | ForEach-Object { "'$_'" }) -join ", "
        $newTxt = [regex]::Replace($txt, '(\$paths\s*=\s*[^\r\n]+)', ('$1, ' + $add), 1)
        Set-Content -Path $f -Value $newTxt -NoNewline
        Write-Host "[FIXED] Added VICTORY_ARABIC_* forwarding to $rel" -ForegroundColor Green
    }
}

function Ensure-ArabicModule {
    param(
        [string]$ModRs,
        [string]$ArabicDst
    )
    $changed = $false
    if (-not (Test-Path $ArabicDst) -or ((Get-FileHash $arabicSrc).Hash -ne (Get-FileHash $ArabicDst).Hash)) {
        Copy-Item $arabicSrc $ArabicDst -Force
        Write-Host "[PATCH] Synced $($ArabicDst.Substring($PortDir.Length + 1))" -ForegroundColor Green
        $changed = $true
    }
    $modTxt = Get-Content -Raw -Path $ModRs
    if ($modTxt -notmatch '(?m)^\s*pub\s+mod\s+arabic\s*;') {
        Copy-Item $ModRs ($ModRs + ".bak") -Force
        $modTxt = [regex]::Replace($modTxt, '(?m)^(\s*pub\s+mod\s+audio\s*;)', "pub mod arabic;`r`n`$1", 1)
        Set-Content -Path $ModRs -Value $modTxt -NoNewline
        Write-Host "[PATCH] Registered pub mod arabic in mod.rs" -ForegroundColor Green
        $changed = $true
    }
    return $changed
}

function Patch-RunRs {
    param(
        [string]$RunRs,
        [string]$HleCrate
    )
    $runTxt = Get-Content -Raw -Path $RunRs
    if ($runTxt -match 'modules::arabic::init_from_env') {
        return $false
    }
    Copy-Item $RunRs ($RunRs + ".bak") -Force
    $hookInit = @"
    ${HleCrate}::modules::arabic::init_from_env();
    // SAFETY: main image stays mapped and no title thread has started yet.
    unsafe {
        ${HleCrate}::modules::arabic::install_text_hooks(
            &hash,
            image.base(),
            image.info().size_of_image as usize,
        );
    }
"@
    if ($runTxt -match '(?m)^(\s*)([a-zA-Z0-9_]+_loader::report_crashes\(\);)') {
        $runTxt = [regex]::Replace($runTxt, '(?m)^(\s*)([a-zA-Z0-9_]+_loader::report_crashes\(\);)', ($hookInit + "`r`n`$1`$2"), 1)
    } else {
        Write-Host "[WARN] Could not find report_crashes() anchor in run.rs" -ForegroundColor Yellow
        return $false
    }
    if ($runTxt -match '(?m)^(\s*)(println!\("title exited with \{code\}"\);)') {
        $runTxt = [regex]::Replace($runTxt, '(?m)^(\s*)(println!\("title exited with \{code\}"\);)', "`$1${HleCrate}::modules::arabic::flush_report(`"title_exited`");`r`n`$1`$2", 1)
    }
    Set-Content -Path $RunRs -Value $runTxt -NoNewline
    Write-Host "[PATCH] Patched $($RunRs.Substring($PortDir.Length + 1)) for Arabic text hooks" -ForegroundColor Green
    return $true
}

# 2. VODKA / LarpCity port (crates\larp-hle + apps\larp)
$larpMod = Join-Path $PortDir "crates\larp-hle\src\modules\mod.rs"
$larpDs = Join-Path $PortDir "crates\larp-hle\src\modules\dstorage.rs"
$larpRun = Join-Path $PortDir "apps\larp\src\run.rs"
$larpArabic = Join-Path $PortDir "crates\larp-hle\src\modules\arabic.rs"
$appCargo = Join-Path $PortDir "apps\larp\Cargo.toml"

if ((Test-Path $larpMod) -and (Test-Path $larpDs) -and (Test-Path $larpRun)) {
    $binName = "larp"
    $portLabel = "LarpCity"
    if ((Test-Path $appCargo) -and ((Get-Content -Raw -Path $appCargo) -match '(?m)^\s*name\s*=\s*"vodka"')) {
        $binName = "vodka"
        $portLabel = "VODKA"
    }

    if (-not (Test-Path $arabicSrc)) {
        Write-Host "[WARN] Missing tools\arabic_hook.rs; cannot patch $portLabel." -ForegroundColor Yellow
        exit 0
    }
    $changed = $false
    if (Ensure-ArabicModule -ModRs $larpMod -ArabicDst $larpArabic) { $changed = $true }

    $dsTxt = Get-Content -Raw -Path $larpDs
    $needsTitleHook = $dsTxt -match '(?m)^\s*let\s+done\s*=\s*fill\(out\);(?!\r?\n\s*if let Ok\(written\) = done)'
    if (($dsTxt -notmatch 'super::arabic::maybe_patch_stream') -or $needsTitleHook) {
        if (-not (Test-Path ($larpDs + ".bak"))) {
            Copy-Item $larpDs ($larpDs + ".bak") -Force
        }
        # Hook dynamically inside fn into_destination (patch Destination::Title first, then Destination::Buffer)
        $dsTxt = [regex]::Replace(
            $dsTxt,
            '(?m)^(\s*)(let\s+done\s*=\s*fill\(out\);)(?!\r?\n\s*if let Ok\(written\) = done)',
            "`$1`$2`r`n`$1if let Ok(written) = done { super::arabic::maybe_patch_stream(is_request_data_rpf(request), request.offset, &mut out[..written]); }",
            1
        )
        $dsTxt = [regex]::Replace(
            $dsTxt,
            '(?m)^(\s*)(return\s+fill\(out\)\.map\(drop\);)',
            "`$1let done = fill(out);`r`n`$1if let Ok(written) = done { super::arabic::maybe_patch_stream(is_request_data_rpf(request), request.offset, &mut out[..written]); }`r`n`$1return done.map(drop);",
            1
        )
        if ($dsTxt -notmatch 'fn is_request_data_rpf') {
            $helper = "`r`nfn is_request_data_rpf(request: &Request) -> bool {`r`n    if (request.options & MEMORY_SOURCE) != 0 || request.source.is_null() {`r`n        return false;`r`n    }`r`n    let file = unsafe { &*request.source.cast::<Instance<File>>() };`r`n    file.state.file.metadata().map(|m| m.len() == 481_544_304).unwrap_or(false)`r`n}`r`n"
            $dsTxt = [regex]::Replace($dsTxt, '(?m)^(fn into_destination\b)', ($helper + "`r`n`$1"), 1)
        }
        Set-Content -Path $larpDs -Value $dsTxt -NoNewline
        Write-Host "[PATCH] Patched dstorage.rs (into_destination) dynamically" -ForegroundColor Green
        $changed = $true
    }

    if (Patch-RunRs -RunRs $larpRun -HleCrate "larp_hle") { $changed = $true }

    $builtExe = Join-Path $PortDir "target\release\$binName.exe"
    $needsBuild = $changed -or (-not (Test-Path $builtExe)) -or ((Get-Item $larpArabic).LastWriteTimeUtc -gt (Get-Item $builtExe).LastWriteTimeUtc)
    if ($needsBuild) {
        $cargo = Get-Command cargo -ErrorAction SilentlyContinue
        if ($cargo) {
            Write-Host "[BUILD] Rebuilding $binName.exe (release)..." -ForegroundColor Cyan
            $prevRustFlags = $env:RUSTFLAGS
            if (($binName -eq "vodka") -and (-not $env:RUSTFLAGS)) {
                $env:RUSTFLAGS = "-C target-cpu=x86-64-v3"
            }
            Push-Location $PortDir
            try {
                & cargo build --release --bin $binName --locked
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "[OK] $portLabel rebuilt with Arabic support!" -ForegroundColor Green
                } else {
                    Write-Host "[WARN] Cargo build exited with code $LASTEXITCODE" -ForegroundColor Yellow
                }
            } finally {
                Pop-Location
                $env:RUSTFLAGS = $prevRustFlags
            }
        } else {
            Write-Host "[WARN] Rust cargo not found. Install Rust or build $binName manually." -ForegroundColor Yellow
        }
    } else {
        Write-Host "[OK] $portLabel already has Arabic support and is up to date!" -ForegroundColor Cyan
    }

    if (Test-Path $builtExe) {
        # Sync patched binary to root / dist / target-triple locations if present (e.g. alongside vodka-launcher.exe)
        foreach ($extraExe in @(
            (Join-Path $PortDir "$binName.exe"),
            (Join-Path $PortDir "dist\vodka-win64\$binName.exe"),
            (Join-Path $PortDir "target\x86_64-pc-windows-msvc\release\$binName.exe")
        )) {
            if ((Test-Path $extraExe) -and ((Get-FileHash $builtExe).Hash -ne (Get-FileHash $extraExe).Hash)) {
                Copy-Item $builtExe $extraExe -Force
                Write-Host "[SYNC] Updated $($extraExe.Substring($PortDir.Length + 1))" -ForegroundColor Green
            }
        }

        # Ensure Direct3D 12 Agility SDK & runtimes are installed and placed beside target\release\$binName.exe
        $relDir = Split-Path -Parent $builtExe
        $relD3d12 = Join-Path $relDir "D3D12\D3D12Core.dll"
        $rootD3d12 = Join-Path $PortDir "D3D12\D3D12Core.dll"
        $getRuntimes = Join-Path $PortDir "scripts\get-runtimes.ps1"
        if ((-not (Test-Path $relD3d12)) -and (-not (Test-Path $rootD3d12)) -and (Test-Path $getRuntimes)) {
            Write-Host "[SETUP] Downloading verified $portLabel runtimes (D3D12, DLSS, Streamline, MFG, FSR, XeSS, SDL3)..." -ForegroundColor Cyan
            try {
                & powershell -NoProfile -ExecutionPolicy Bypass -File $getRuntimes -Destination $PortDir
            } catch {
                Write-Host "[WARN] get-runtimes.ps1 failed: $_" -ForegroundColor Yellow
            }
        }
        if ((Test-Path $rootD3d12) -and (-not (Test-Path $relD3d12))) {
            New-Item -ItemType Directory -Path (Join-Path $relDir "D3D12") -Force | Out-Null
            Copy-Item (Join-Path $PortDir "D3D12\*") (Join-Path $relDir "D3D12") -Recurse -Force
            Write-Host "[SETUP] Synced D3D12 Agility SDK beside target\release\$binName.exe" -ForegroundColor Green
        }
        $rootSdl = Join-Path $PortDir "SDL3.dll"
        $relSdl = Join-Path $relDir "SDL3.dll"
        if ((Test-Path $rootSdl) -and (-not (Test-Path $relSdl))) {
            Copy-Item $rootSdl $relSdl -Force
        }
    }
    exit 0
}

# 3. Mandy / Leonida D3D12 port (d3d12\crates\leonida-hle)
$d3d12Dir = Join-Path $PortDir "d3d12"
$modRs = Join-Path $d3d12Dir "crates\leonida-hle\src\modules\mod.rs"
$dstorageRs = Join-Path $d3d12Dir "crates\leonida-hle\src\modules\dstorage.rs"
$runRs = Join-Path $d3d12Dir "apps\leonida\src\run.rs"
$arabicDst = Join-Path $d3d12Dir "crates\leonida-hle\src\modules\arabic.rs"

if ((Test-Path $modRs) -and (Test-Path $dstorageRs) -and (Test-Path $runRs)) {
    if (-not (Test-Path $arabicSrc)) {
        Write-Host "[WARN] Missing tools\arabic_hook.rs; cannot patch Mandy/Leonida." -ForegroundColor Yellow
        exit 0
    }
    $changed = $false
    if (Ensure-ArabicModule -ModRs $modRs -ArabicDst $arabicDst) { $changed = $true }

    $dsTxt = Get-Content -Raw -Path $dstorageRs
    if ($dsTxt -notmatch 'super::arabic::maybe_patch_stream') {
        Copy-Item $dstorageRs ($dstorageRs + ".bak") -Force
        $dsTxt = [regex]::Replace(
            $dsTxt,
            '(?m)^(\s*)(let\s+filled\s*=\s*fill\(out\)\.map\(drop\);)',
            "`$1let done = fill(out);`r`n`$1if let Ok(written) = done { super::arabic::maybe_patch_stream(is_request_data_rpf(request), request.offset, &mut out[..written]); }`r`n`$1let filled = done.map(drop);",
            1
        )
        if ($dsTxt -notmatch 'super::arabic::maybe_patch_stream') {
            $dsTxt = [regex]::Replace(
                $dsTxt,
                '(?m)^(\s*)(let\s+done\s*=\s*fill\(out\);)',
                "`$1let done = fill(out);`r`n`$1if let Ok(written) = done { super::arabic::maybe_patch_stream(is_request_data_rpf(request), request.offset, &mut out[..written]); }",
                1
            )
        }
    if ($dsTxt -notmatch 'fn is_request_data_rpf') {
        $helper = "`r`nfn is_request_data_rpf(request: &Request) -> bool {`r`n    if (request.options & MEMORY_SOURCE) != 0 || request.source.is_null() {`r`n        return false;`r`n    }`r`n    let file = unsafe { &*request.source.cast::<Instance<File>>() };`r`n    file.state.name.to_ascii_lowercase().ends_with(`"data.rpf`")`r`n}`r`n"
        $dsTxt = [regex]::Replace($dsTxt, '(?m)^(fn into_destination\b)', ($helper + "`r`n`$1"), 1)
    }
    Set-Content -Path $dstorageRs -Value $dsTxt -NoNewline
        Write-Host "[PATCH] Patched Mandy dstorage.rs (into_destination) dynamically" -ForegroundColor Green
        $changed = $true
    }

    if (Patch-RunRs -RunRs $runRs -HleCrate "leonida_hle") { $changed = $true }

    $leonidaExe = Join-Path $d3d12Dir "target\diag\leonida.exe"
    $needsBuild = $changed -or (-not (Test-Path $leonidaExe)) -or ((Get-Item $arabicDst).LastWriteTimeUtc -gt (Get-Item $leonidaExe).LastWriteTimeUtc)
    if ($needsBuild) {
        $cargo = Get-Command cargo -ErrorAction SilentlyContinue
        if ($cargo) {
            Write-Host "[BUILD] Rebuilding leonida.exe (diag)..." -ForegroundColor Cyan
            Push-Location $d3d12Dir
            try {
                & cargo build --profile diag --bin leonida --locked
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "[OK] Mandy/Leonida rebuilt with Arabic support!" -ForegroundColor Green
                } else {
                    Write-Host "[WARN] Cargo build exited with code $LASTEXITCODE" -ForegroundColor Yellow
                }
            } finally {
                Pop-Location
            }
        } else {
            Write-Host "[WARN] Rust cargo not found. Install Rust or build d3d12 manually." -ForegroundColor Yellow
        }
    } else {
        Write-Host "[OK] Mandy/Leonida already has Arabic support and is up to date!" -ForegroundColor Cyan
    }
}
