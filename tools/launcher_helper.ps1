param(
    [Parameter(Mandatory=$true)][string]$Action,
    [Parameter(Mandatory=$true)][string]$RootDir,
    [string]$Arg1 = "",
    [string]$Arg2 = ""
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$CfgPath = Join-Path $RootDir "arabic_launcher.cfg"
$LocalModsDir = Join-Path $RootDir "mods"
if (-not (Test-Path $LocalModsDir)) {
    $RelCandidate = Join-Path $RootDir "release\GTA6-Arabic-v0.8\mods"
    if (Test-Path $RelCandidate) { $LocalModsDir = $RelCandidate }
}

function Parse-VerTuple([string]$tag) {
    if ($tag -match '(\d+)\.(\d+)(?:\.(\d+))?') {
        $maj = [int]$matches[1]
        $min = [int]$matches[2]
        $pat = if ($matches[3]) { [int]$matches[3] } else { 0 }
        return @($maj, $min, $pat)
    }
    return @(0, 0, 0)
}

function Is-NewerVer([string]$localTag, [string]$remoteTag) {
    $a = Parse-VerTuple $localTag
    $b = Parse-VerTuple $remoteTag
    for ($i = 0; $i -lt 3; $i++) {
        if ($b[$i] -gt $a[$i]) { return $true }
        if ($b[$i] -lt $a[$i]) { return $false }
    }
    return $false
}

switch ($Action) {
    "update" {
        $verFile = Join-Path $RootDir "version.txt"
        $localVer = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { "v0.8" }
        $headers = @{ "User-Agent" = "GTA6-Arabic-Launcher" }
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/Tetn5/GTA6-Arabic/releases/latest" -Headers $headers
        $remoteVer = [string]$rel.tag_name
        if (-not $remoteVer -or -not (Is-NewerVer $localVer $remoteVer)) {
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

            $builtIn = @("ar_font_ibm_plex.bin","ar_font_tahoma.bin","ar_font_thmanyah_sans.bin","ar_font_thmanyah_serif.bin")
            $fDir = Join-Path $LocalModsDir "arabic_data\fonts"
            $savedFonts = @()
            if (Test-Path $fDir) {
                $tmpFonts = Join-Path $env:TEMP "gta6_arabic_custom_fonts"
                New-Item -ItemType Directory -Force -Path $tmpFonts | Out-Null
                foreach ($cf in (Get-ChildItem $fDir -Filter "*.bin" | Where-Object { $builtIn -notcontains $_.Name })) {
                    $sp = Join-Path $tmpFonts $cf.Name
                    Copy-Item $cf.FullName $sp -Force
                    $savedFonts += $sp
                }
            }

            # Handle nested single folder if zip has top-level folder
            $srcCopy = $tmpDir
            $topItems = @(Get-ChildItem $tmpDir)
            if ($topItems.Count -eq 1 -and $topItems[0].PSIsContainer) {
                $srcCopy = $topItems[0].FullName
            }
            Copy-Item "$srcCopy\*" $RootDir -Recurse -Force

            if (Test-Path $fDir) {
                foreach ($sp in $savedFonts) {
                    Copy-Item $sp (Join-Path $fDir (Split-Path $sp -Leaf)) -Force
                }
            }
            Set-Content -LiteralPath $verFile -Value $remoteVer -NoNewline -Encoding UTF8
            Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue
            Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
            Write-Output "UPDATED_TO:$remoteVer"
        }
    }
}
