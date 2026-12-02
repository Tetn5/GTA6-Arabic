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

    $dsTxt = Get-Content -Raw -Path $dstorageRs
    if ($dsTxt -notmatch 'super::arabic::maybe_patch_stream') {
        Copy-Item $dstorageRs ($dstorageRs + ".bak") -Force
        $newTxt = $dsTxt.Replace(
            "        let size = request.source_size as usize;`r`n        return into_destination(request, size, |out| read_into(request, out).map(|()| size))",
            "        let size = request.source_size as usize;`r`n        let is_data_rpf = is_request_data_rpf(request);`r`n        return into_destination(request, size, |out| {`r`n            read_into(request, out)?;`r`n            super::arabic::maybe_patch_stream(is_data_rpf, request.offset, out);`r`n            Ok(size)`r`n        })"
        )
        $oldBlock = "    into_destination(request, size, |out| match tables {`r`n        Some(tables) => {`r`n            let _unpacking = leonida_gpu::timeline::span(`"streaming: unpacking BCPack`");`r`n            bcpack_dump(bc, &source, out.len());`r`n            bcpack::decode(bc, &source, out, tables)`r`n                .map(|()| out.len())`r`n                .map_err(|e| fail(INVALID_DATA, &e.to_string()))`r`n        }`r`n        None => {`r`n            let _inflating = leonida_gpu::timeline::span(`"streaming: inflating`");`r`n            inflate(&source, out).map_err(|hr| fail(hr, `"zlib`"))`r`n        }`r`n    })?;"
        $newBlock = "    let is_data_rpf = is_request_data_rpf(request);`r`n    into_destination(request, size, |out| {`r`n        let written = match tables {`r`n            Some(tables) => {`r`n                let _unpacking = leonida_gpu::timeline::span(`"streaming: unpacking BCPack`");`r`n                bcpack_dump(bc, &source, out.len());`r`n                bcpack::decode(bc, &source, out, tables)`r`n                    .map(|()| out.len())`r`n                    .map_err(|e| fail(INVALID_DATA, &e.to_string()))?`r`n            }`r`n            None => {`r`n                let _inflating = leonida_gpu::timeline::span(`"streaming: inflating`");`r`n                inflate(&source, out).map_err(|hr| fail(hr, `"zlib`"))?`r`n            }`r`n        };`r`n        super::arabic::maybe_patch_stream(is_data_rpf, request.offset, &mut out[..written]);`r`n        Ok(written)`r`n    })?;"
        $newTxt = $newTxt.Replace($oldBlock, $newBlock)
        if ($newTxt -notmatch 'fn is_request_data_rpf') {
            $helper = "`r`nfn is_request_data_rpf(request: &Request) -> bool {`r`n    if (request.options & MEMORY_SOURCE) != 0 || request.source.is_null() {`r`n        return false;`r`n    }`r`n    let file = unsafe { &*request.source.cast::<Instance<File>>() };`r`n    file.state.name.to_ascii_lowercase().ends_with(`"data.rpf`")`r`n}`r`n"
            $newTxt = $newTxt.Replace("/// Inflates a zlib stream", $helper + "`r`n/// Inflates a zlib stream")
        }
        if ($newTxt -ne $dsTxt -and $newTxt -match 'super::arabic::maybe_patch_stream') {
            Set-Content -Path $dstorageRs -Value $newTxt -NoNewline
            Write-Host "[PATCH] Patched dstorage.rs for LAR1/LAF1 streaming" -ForegroundColor Green
            $patchedRust = $true
        } else {
            Write-Host "[WARN] dstorage.rs layout changed in this port update; skipping dstorage patch safely." -ForegroundColor Yellow
        }
    }

    $runTxt = Get-Content -Raw -Path $runRs
    if ($runTxt -notmatch 'leonida_hle::modules::arabic::init_from_env') {
        Copy-Item $runRs ($runRs + ".bak") -Force
        $newRunTxt = $runTxt.Replace(
            "    if !execute {`r`n        println!(`"not executing (pass --execute to start the title)`");`r`n        return Ok(());`r`n    }`r`n    leonida_loader::report_crashes();",
            "    if !execute {`r`n        println!(`"not executing (pass --execute to start the title)`");`r`n        return Ok(());`r`n    }`r`n    leonida_hle::modules::arabic::init_from_env();`r`n    unsafe {`r`n        leonida_hle::modules::arabic::install_text_hooks(`r`n            &hash,`r`n            image.base(),`r`n            image.info().size_of_image as usize,`r`n        );`r`n    }`r`n    leonida_loader::report_crashes();"
        )
        $newRunTxt = $newRunTxt.Replace(
            "    println!(`"title exited with {code}`");",
            "    leonida_hle::modules::arabic::flush_report(`"title_exited`");`r`n    println!(`"title exited with {code}`");"
        )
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
