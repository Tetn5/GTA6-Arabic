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

# 2. Check Mandy / Leonida D3D12 Rust source port
$d3d12Dir = Join-Path $PortDir "d3d12"
$modRs = Join-Path $d3d12Dir "crates\leonida-hle\src\modules\mod.rs"
$dstorageRs = Join-Path $d3d12Dir "crates\leonida-hle\src\modules\dstorage.rs"
$runRs = Join-Path $d3d12Dir "apps\leonida\src\run.rs"
$arabicDst = Join-Path $d3d12Dir "crates\leonida-hle\src\modules\arabic.rs"

if ((Test-Path $modRs) -and (Test-Path $dstorageRs) -and (Test-Path $runRs)) {
    if (-not (Test-Path $arabicSrc)) {
        Write-Host "[WARN] Missing tools\arabic_hook.rs; cannot patch Rust source." -ForegroundColor Yellow
        exit 0
    }

    $patchedRust = $false

    if (-not (Test-Path $arabicDst)) {
        Copy-Item $arabicSrc $arabicDst -Force
        Write-Host "[PATCH] Added crates\leonida-hle\src\modules\arabic.rs" -ForegroundColor Green
        $patchedRust = $true
    } elseif ((Get-FileHash $arabicSrc -Algorithm SHA256).Hash -ne (Get-FileHash $arabicDst -Algorithm SHA256).Hash) {
        Copy-Item $arabicSrc $arabicDst -Force
        Write-Host "[PATCH] Updated crates\leonida-hle\src\modules\arabic.rs" -ForegroundColor Green
        $patchedRust = $true
    }

    $modTxt = Get-Content -Raw -Path $modRs
    if ($modTxt -notmatch 'pub mod arabic;') {
        Copy-Item $modRs ($modRs + ".bak") -Force
        $modTxt = $modTxt -replace 'pub mod audio;', "pub mod arabic;`r`npub mod audio;"
        Set-Content -Path $modRs -Value $modTxt -NoNewline
        Write-Host "[PATCH] Registered pub mod arabic in mod.rs" -ForegroundColor Green
        $patchedRust = $true
    }

    $dsTxt = (Get-Content -Raw -Path $dstorageRs) -replace "`r`n", "`n"
    if ($dsTxt -notmatch 'super::arabic::maybe_patch_stream') {
        Copy-Item $dstorageRs ($dstorageRs + ".bak") -Force
        $nl = "`n"
        $newTxt = $dsTxt.Replace(
            "        let size = request.source_size as usize;${nl}        return into_destination(request, size, |out| read_into(request, out).map(|()| size))",
            "        let size = request.source_size as usize;${nl}        let is_data_rpf = is_request_data_rpf(request);${nl}        return into_destination(request, size, |out| {${nl}            read_into(request, out)?;${nl}            super::arabic::maybe_patch_stream(is_data_rpf, request.offset, out);${nl}            Ok(size)${nl}        })"
        )
        $oldBlock = @(
            "    into_destination(request, size, |out| match tables {",
            "        Some(tables) => {",
            "            let _unpacking = leonida_gpu::timeline::span(`"streaming: unpacking BCPack`");",
            "            bcpack_dump(bc, &source, out.len());",
            "            bcpack::decode(bc, &source, out, tables)",
            "                .map(|()| out.len())",
            "                .map_err(|e| fail(INVALID_DATA, &e.to_string()))",
            "        }",
            "        None => {",
            "            let _inflating = leonida_gpu::timeline::span(`"streaming: inflating`");",
            "            inflate(&source, out).map_err(|hr| fail(hr, `"zlib`"))",
            "        }",
            "    })?;"
        ) -join $nl
        $newBlock = @(
            "    let is_data_rpf = is_request_data_rpf(request);",
            "    into_destination(request, size, |out| {",
            "        let written = match tables {",
            "            Some(tables) => {",
            "                let _unpacking = leonida_gpu::timeline::span(`"streaming: unpacking BCPack`");",
            "                bcpack_dump(bc, &source, out.len());",
            "                bcpack::decode(bc, &source, out, tables)",
            "                    .map(|()| out.len())",
            "                    .map_err(|e| fail(INVALID_DATA, &e.to_string()))?",
            "            }",
            "            None => {",
            "                let _inflating = leonida_gpu::timeline::span(`"streaming: inflating`");",
            "                inflate(&source, out).map_err(|hr| fail(hr, `"zlib`"))?",
            "            }",
            "        };",
            "        super::arabic::maybe_patch_stream(is_data_rpf, request.offset, &mut out[..written]);",
            "        Ok(written)",
            "    })?;"
        ) -join $nl
        $newTxt = $newTxt.Replace($oldBlock, $newBlock)
        if ($newTxt -notmatch 'fn is_request_data_rpf') {
            $helper = "${nl}fn is_request_data_rpf(request: &Request) -> bool {${nl}    if (request.options & MEMORY_SOURCE) != 0 || request.source.is_null() {${nl}        return false;${nl}    }${nl}    let file = unsafe { &*request.source.cast::<Instance<File>>() };${nl}    file.state.name.to_ascii_lowercase().ends_with(`"data.rpf`")${nl}}${nl}"
            $newTxt = $newTxt.Replace("/// Inflates a zlib stream", $helper + "${nl}/// Inflates a zlib stream")
        }
        if ($newTxt -ne $dsTxt -and $newTxt -match 'super::arabic::maybe_patch_stream') {
            Set-Content -Path $dstorageRs -Value $newTxt -NoNewline
            Write-Host "[PATCH] Patched dstorage.rs for LAR1/LAF1 streaming" -ForegroundColor Green
            $patchedRust = $true
        } else {
            Write-Host "[WARN] dstorage.rs layout changed in this port update; skipping dstorage patch safely." -ForegroundColor Yellow
        }
    }

    $runTxt = (Get-Content -Raw -Path $runRs) -replace "`r`n", "`n"
    if ($runTxt -notmatch 'leonida_hle::modules::arabic::init_from_env') {
        Copy-Item $runRs ($runRs + ".bak") -Force
        $nl = "`n"
        $newRunTxt = $runTxt.Replace(
            "    if !execute {${nl}        println!(`"not executing (pass --execute to start the title)`");${nl}        return Ok(());${nl}    }${nl}    leonida_loader::report_crashes();",
            "    if !execute {${nl}        println!(`"not executing (pass --execute to start the title)`");${nl}        return Ok(());${nl}    }${nl}    leonida_hle::modules::arabic::init_from_env();${nl}    unsafe {${nl}        leonida_hle::modules::arabic::install_text_hooks(${nl}            &hash,${nl}            image.base(),${nl}            image.info().size_of_image as usize,${nl}        );${nl}    }${nl}    leonida_loader::report_crashes();"
        )
        if ($newRunTxt -notmatch 'flush_report') {
            $newRunTxt = $newRunTxt.Replace(
                "    println!(`"title exited with {code}`");",
                "    leonida_hle::modules::arabic::flush_report(`"title_exited`");${nl}    println!(`"title exited with {code}`");"
            )
        }
        if ($newRunTxt -ne $runTxt -and $newRunTxt -match 'leonida_hle::modules::arabic::init_from_env') {
            Set-Content -Path $runRs -Value $newRunTxt -NoNewline
            Write-Host "[PATCH] Patched run.rs for Arabic text hooks" -ForegroundColor Green
            $patchedRust = $true
        } else {
            Write-Host "[WARN] run.rs layout changed in this port update; skipping run.rs patch safely." -ForegroundColor Yellow
        }
    }

    if ($patchedRust) {
        $cargo = Get-Command cargo -ErrorAction SilentlyContinue
        if ($cargo) {
            Write-Host "[BUILD] Rebuilding leonida.exe (this may take a minute)..." -ForegroundColor Cyan
            Push-Location $d3d12Dir
            try {
                & cargo build --profile diag --bin leonida --locked
                if ($LASTEXITCODE -eq 0) {
                    Write-Host "[OK] Port rebuilt with Arabic support!" -ForegroundColor Green
                } else {
                    Write-Host "[WARN] Cargo build exited with code $LASTEXITCODE - restoring .bak files safely..." -ForegroundColor Yellow
                    foreach ($f in @($modRs, $dstorageRs, $runRs)) {
                        if (Test-Path ($f + ".bak")) { Copy-Item ($f + ".bak") $f -Force }
                    }
                }
            } finally {
                Pop-Location
            }
        } else {
            Write-Host "[WARN] Rust cargo not found. Install Rust or build d3d12 manually." -ForegroundColor Yellow
        }
    } else {
        Write-Host "[OK] Mandy/Leonida d3d12 port already has Arabic support!" -ForegroundColor Cyan
    }
}
