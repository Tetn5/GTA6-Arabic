param(
    [Parameter(Mandatory=$true)][string]$RootDir
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.IO.Compression.FileSystem

$CfgPath    = Join-Path $RootDir "arabic_launcher.cfg"
$PortsRoot  = Join-Path $RootDir "ports"
$SchemaPath = Join-Path $RootDir "tools\port_settings_schema.json"
$IconsDir   = Join-Path $RootDir "tools\port_icons"
$LocalModsDir = Join-Path $RootDir "mods"
if (-not (Test-Path $LocalModsDir)) {
    $RelCandidate = Join-Path $RootDir "release\GTA6-Arabic-v0.8\mods"
    if (Test-Path $RelCandidate) { $LocalModsDir = $RelCandidate }
}

function Parse-VerTuple([string]$tag) {
    if ($tag -and ($tag -match '(\d+)\.(\d+)(?:\.(\d+))?')) {
        $p = if ($matches[3]) { [int]$matches[3] } else { 0 }
        return @([int]$matches[1], [int]$matches[2], $p)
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

$PORT_CATALOG = @(
    @{ Id = "vodka";      Name = "vodka";      Repo = "skuza-oss/vodka";     Tags = "Windows  •  NVIDIA / AMD";         AssetHint = "win64.zip" },
    @{ Id = "larp-amd";   Name = "larp-amd";   Repo = "iceboerg00/larp-amd"; Tags = "Windows  •  AMD / NVIDIA / Intel"; AssetHint = ".zip" },
    @{ Id = "larpcity";   Name = "LarpCity";   Repo = "larpcity/larp";       Tags = "Windows  •  NVIDIA / AMD / Arc";   AssetHint = "windows-FULL.zip" },
    @{ Id = "vodka-rdna"; Name = "vodka-rdna"; Repo = "VGLALALA/vodka-rdna"; Tags = "Windows  •  RT  •  AMD / NVIDIA";  AssetHint = "win64.zip" }
)

$FONT_META = @{
    "ibm_plex"       = @{ Title = "IBM Plex Arabic"; CropY = 132 }
    "thmanyah_sans"  = @{ Title = "Thmanyah Sans";   CropY = 340 }
    "thmanyah_serif" = @{ Title = "Thmanyah Serif";  CropY = 548 }
    "tahoma"         = @{ Title = "Tahoma Classic";  CropY = 756 }
}

function Find-GameDir($cfg) {
    if ($cfg["game_dir"] -and (Test-Path $cfg["game_dir"])) { return $cfg["game_dir"] }
    $appCfg = Join-Path $env:APPDATA "app.skuza.vodka\launcher-config.json"
    if (Test-Path $appCfg) {
        try {
            $j = Get-Content $appCfg -Raw | ConvertFrom-Json
            if ($j.gamePath -and (Test-Path $j.gamePath)) { return $j.gamePath }
            if ($j.paths.gameDir -and (Test-Path $j.paths.gameDir)) { return $j.paths.gameDir }
        } catch {}
    }
    foreach ($d in @("P:\GTA6", "C:\GTA6", "D:\GTA6", "E:\GTA6")) {
        if (Test-Path $d) {
            if (Test-Path (Join-Path $d "game_scarlett_master.exe")) { return $d }
            $sub = Get-ChildItem $d -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName "game_scarlett_master.exe") } | Select-Object -First 1
            if ($sub) { return $sub.FullName }
        }
    }
    return ""
}

function Test-PortFolder($dir) {
    if (-not $dir -or -not (Test-Path $dir)) { return $false }
    foreach ($f in @("vodka.exe","larp.exe","vodka-launcher.exe","larp-launcher.exe","target\release\vodka.exe","target\release\larp.exe","mods")) {
        if (Test-Path (Join-Path $dir $f)) { return $true }
    }
    $anyExe = Get-ChildItem $dir -Filter "*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    return ($null -ne $anyExe)
}

function Discover-Ports($cfg) {
    $found = @{}
    foreach ($p in $PORT_CATALOG) {
        $id = $p.Id
        $saved = $cfg["port_path_$id"]
        if (Test-PortFolder $saved) { $found[$id] = $saved; continue }
        $cands = @(
            (Join-Path $PortsRoot $id),
            "P:\pi agents\Projects\$id",
            "C:\$id",
            "D:\$id"
        )
        if ($id -eq "vodka" -and $cfg["vodka_dir"] -and (Test-PortFolder $cfg["vodka_dir"])) {
            $cands = @($cfg["vodka_dir"]) + $cands
        }
        foreach ($c in $cands) {
            if (Test-PortFolder $c) { $found[$id] = $c; break }
        }
    }
    foreach ($k in $cfg.Keys) {
        if ($k -match '^custom_port_(.+)$') {
            $cid = $matches[1]
            if (Test-PortFolder $cfg[$k]) { $found["custom:$cid"] = $cfg[$k] }
        }
    }
    return $found
}

function Get-PortModsTargets($portDir) {
    if (-not $portDir -or -not (Test-Path $portDir)) { return @() }
    $targets = @()
    if (Test-Path (Join-Path $portDir "target\release")) {
        $m1 = Join-Path $portDir "target\release\mods"
        if (-not (Test-Path $m1)) { New-Item -ItemType Directory -Force -Path $m1 | Out-Null }
        $targets += $m1
    }
    $m2 = Join-Path $portDir "mods"
    if (-not (Test-Path $m2)) { New-Item -ItemType Directory -Force -Path $m2 | Out-Null }
    if ($targets -notcontains $m2) { $targets += $m2 }
    return $targets
}

function Sync-LauncherJsonLang($lang) {
    foreach ($rel in @("app.skuza.vodka\launcher-config.json", "larp\launcher-config.json", "larpcity\launcher-config.json")) {
        $p = Join-Path $env:APPDATA $rel
        if (Test-Path $p) {
            try {
                $raw = Get-Content $p -Raw
                if ($raw -match '"gameLanguage"\s*:') {
                    $raw = [regex]::Replace($raw, '"gameLanguage"\s*:\s*"[^"]*"', "`"gameLanguage`": `"$lang`"")
                    Set-Content -LiteralPath $p -Value $raw -NoNewline
                }
            } catch {}
        }
    }
}

function Sync-PortMod($portDir, $mode, $font, [switch]$FullCopy) {
    if (-not $portDir -or -not (Test-Path $portDir)) { return $false }
    $srcData = Join-Path $LocalModsDir "arabic_data"
    $srcPack = Join-Path $srcData "ar_strings_packed.bin"
    $srcSubs = Join-Path $srcData "ar_subtitles_only.bin"
    $srcDll  = Join-Path $LocalModsDir "gta6_arabic_fr.dll"

    foreach ($dstMods in (Get-PortModsTargets $portDir)) {
        $dstData = Join-Path $dstMods "arabic_data"
        New-Item -ItemType Directory -Force -Path (Join-Path $dstData "fonts") | Out-Null

        $dstPack = Join-Path $dstData "ar_strings_packed.bin"
        if ($FullCopy -or -not (Test-Path $dstPack) -or ((Get-Item $srcPack).Length -ne (Get-Item $dstPack).Length)) {
            Copy-Item $srcPack $dstPack -Force
        }
        if (Test-Path $srcSubs) {
            $dstSubs = Join-Path $dstData "ar_subtitles_only.bin"
            if ($FullCopy -or -not (Test-Path $dstSubs) -or ((Get-Item $srcSubs).Length -ne (Get-Item $dstSubs).Length)) {
                Copy-Item $srcSubs $dstSubs -Force
            }
        }
        foreach ($sf in Get-ChildItem (Join-Path $srcData "fonts") -Filter "*.bin") {
            $df = Join-Path $dstData "fonts\$($sf.Name)"
            if ($FullCopy -or -not (Test-Path $df) -or ($sf.Length -ne (Get-Item $df).Length)) {
                Copy-Item $sf.FullName $df -Force
            }
        }
        foreach ($ini in @("gta6_arabic_fr.ini", "gta6_arabic_subs.ini")) {
            $srcIni = Join-Path $LocalModsDir $ini
            $dstIni = Join-Path $dstMods $ini
            if (Test-Path $srcIni) {
                $txt = (Get-Content $srcIni -Raw) -replace '(?m)^font\s*=.*',"font = $font"
                Set-Content -LiteralPath $dstIni -Value $txt -NoNewline
            }
        }
        foreach ($old in @("gta6_arabic_fr.dll","gta6_arabic_subs.dll","gta6_arabic_fr.dll.disabled")) {
            $op = Join-Path $dstMods $old
            if (Test-Path $op) { Remove-Item $op -Force }
        }
        if ($mode -eq "subs") {
            Copy-Item $srcDll (Join-Path $dstMods "gta6_arabic_subs.dll") -Force
        } elseif ($mode -eq "disabled") {
            Copy-Item $srcDll (Join-Path $dstMods "gta6_arabic_fr.dll.disabled") -Force
        } else {
            Copy-Item $srcDll (Join-Path $dstMods "gta6_arabic_fr.dll") -Force
        }
    }
    Sync-LauncherJsonLang $(if ($mode -eq "full") { "fr-FR" } else { "en-US" })
    return $true
}

function Find-SettingsIni($portDir) {
    $cands = @(
        "P:\larp-data\7952987A\settings.ini",
        (Join-Path $env:LOCALAPPDATA "larp\7952987A\settings.ini"),
        (Join-Path $env:LOCALAPPDATA "VIctory\7952987A\settings.ini"),
        (Join-Path $env:LOCALAPPDATA "VIctory\settings.ini"),
        (Join-Path $env:APPDATA "app.skuza.vodka\7952987A\settings.ini")
    )
    if ($portDir) {
        $cands = @(
            (Join-Path $portDir "data\7952987A\settings.ini"),
            (Join-Path $portDir "larp-data\7952987A\settings.ini"),
            (Join-Path $portDir "settings.ini"),
            (Join-Path $portDir "target\release\settings.ini")
        ) + $cands
    }
    foreach ($c in $cands) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    if (Test-Path "P:\larp-data\7952987A") {
        $p = "P:\larp-data\7952987A\settings.ini"
        Set-Content -LiteralPath $p -Value "[picture]`r`n" -Encoding UTF8
        return $p
    }
    if ($portDir -and (Test-Path $portDir)) {
        $d = Join-Path $portDir "larp-data\7952987A"
        New-Item -ItemType Directory -Force -Path $d | Out-Null
        $p = Join-Path $d "settings.ini"
        Set-Content -LiteralPath $p -Value "[picture]`r`n" -Encoding UTF8
        return $p
    }
    return ""
}

$I18N = @{
    ar = @{
        Title       = "معرّب ومشغّل GTA VI"
        LangBtn     = "EN"
        NavPorts    = "البورتات"
        NavFonts    = "الخطوط"
        NavSettings = "الإعدادات"
        NavUpdates  = "التحديثات"
        Play        = "تشغيل اللعبة"
        ActiveLbl   = "البورت المحدد"
        NoneActive  = "غير محدد"
        GameDir     = "مجلد اللعبة"
        Browse      = "تحديد"
        ModeLbl     = "وضع التعريب"
        ModeFull    = "تعريب كامل"
        ModeSubs    = "حوارات فقط"
        ModeOff     = "معطل"
        PortsHdr    = "مكتبة البورتات"
        AddCustom   = "+ بورت محلي"
        Download    = "تحميل"
        Locate      = "ربط مجلد"
        Activate    = "تفعيل وتعريب"
        ActiveTag   = "مفعّل"
        OpenDir     = "المجلد"
        Downloading = "جاري التحميل..."
        Extracting  = "جاري فك الضغط والتعريب..."
        FontsHdr    = "الخطوط العربية"
        ImportFont  = "+ استيراد خط"
        ViewSlice   = "الخط المحدد"
        ViewAll     = "مقارنة الكل"
        SetHdr      = "إعدادات البورت"
        SearchPh    = "بحث في الإعدادات..."
        CatAll      = "الكل"
        CatLaunch   = "التشغيل والذاكرة"
        CatDisplay  = "العرض والترقية"
        CatLight    = "الإضاءة والأشعة"
        CatShadow   = "الظلال والمياه"
        CatWorld    = "العالم والكساءات"
        ResetDef    = "إعادة الافتراضي"
        OpenIni     = "ملف INI"
        UpdHdr      = "التحديثات"
        CurVer      = "الإصدار المثبت"
        CheckUpd    = "فحص التحديثات"
        InstallUpd  = "تنزيل وتثبيت"
        UpdIdle     = "اضغط فحص التحديثات للتحقق من المستودع."
        UpdChecking = "جاري الفحص..."
        UpdLatest   = "أنت على أحدث إصدار"
        UpdAvail    = "إصدار جديد متاح:"
        UpdRunning  = "جاري التنزيل والتحديث..."
        UpdSuccess  = "تم التحديث إلى"
        Ready       = "جاهز"
        Saved       = "تم الحفظ:"
        Activated   = "تم تفعيل وتعريب:"
        FontApplied = "الخط النشط:"
        NeedGame    = "حدد مجلد اللعبة أو شغّل لانشر البورت"
    }
    en = @{
        Title       = "GTA VI Arabic Launcher"
        LangBtn     = "عربي"
        NavPorts    = "Ports"
        NavFonts    = "Fonts"
        NavSettings = "Port Settings"
        NavUpdates  = "Updates"
        Play        = "Launch Game"
        ActiveLbl   = "Target Port"
        NoneActive  = "None selected"
        GameDir     = "Game Folder"
        Browse      = "Browse"
        ModeLbl     = "Mode"
        ModeFull    = "Full Arabic"
        ModeSubs    = "Subtitles Only"
        ModeOff     = "Off"
        PortsHdr    = "Port Library"
        AddCustom   = "+ Local Port"
        Download    = "Download"
        Locate      = "Locate"
        Activate    = "Activate"
        ActiveTag   = "Active"
        OpenDir     = "Folder"
        Downloading = "Downloading..."
        Extracting  = "Extracting & installing mod..."
        FontsHdr    = "Arabic Fonts"
        ImportFont  = "+ Import Font"
        ViewSlice   = "Selected Font"
        ViewAll     = "Compare All"
        SetHdr      = "Port Settings"
        SearchPh    = "Filter settings..."
        CatAll      = "All"
        CatLaunch   = "Launch & Memory"
        CatDisplay  = "Display & Upscaling"
        CatLight    = "Lighting & RT"
        CatShadow   = "Shadows & Water"
        CatWorld    = "World & Textures"
        ResetDef    = "Reset Defaults"
        OpenIni     = "Open INI"
        UpdHdr      = "Updates"
        CurVer      = "Installed Build"
        CheckUpd    = "Check Updates"
        InstallUpd  = "Download & Install"
        UpdIdle     = "Check GitHub repository for newer builds."
        UpdChecking = "Checking repository..."
        UpdLatest   = "Up to date"
        UpdAvail    = "Update available:"
        UpdRunning  = "Downloading & applying update..."
        UpdSuccess  = "Updated to"
        Ready       = "Ready"
        Saved       = "Saved:"
        Activated   = "Activated & localized:"
        FontApplied = "Active font:"
        NeedGame    = "Select Game Folder or use port launcher"
    }
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="GTA VI Arabic Launcher"
        Width="980" Height="650"
        MinWidth="880" MinHeight="560"
        WindowStartupLocation="CenterScreen"
        WindowStyle="None"
        ResizeMode="CanResize"
        Background="#0B0C0E"
        Foreground="#ECEFF4"
        FontFamily="Segoe UI"
        UseLayoutRounding="True"
        SnapsToDevicePixels="True">

    <shell:WindowChrome.WindowChrome>
        <shell:WindowChrome CaptionHeight="0" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0"/>
    </shell:WindowChrome.WindowChrome>

    <Window.Resources>
        <SolidColorBrush x:Key="{x:Static SystemColors.WindowBrushKey}" Color="#161920"/>
        <SolidColorBrush x:Key="{x:Static SystemColors.ControlTextBrushKey}" Color="#ECEFF4"/>

        <Style x:Key="CapBtn" TargetType="Button">
            <Setter Property="Width" Value="40"/>
            <Setter Property="Height" Value="36"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#8A93A2"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1B1F27"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="CloseBtn" TargetType="Button" BasedOn="{StaticResource CapBtn}">
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#C93535"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="NavBtn" TargetType="Button">
            <Setter Property="Height" Value="36"/>
            <Setter Property="Margin" Value="8,1"/>
            <Setter Property="Padding" Value="12,0"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#8A93A2"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="5">
                            <Grid>
                                <Border x:Name="ind" Width="2.5" HorizontalAlignment="Left" Margin="0,7" CornerRadius="1" Background="Transparent"/>
                                <ContentPresenter VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                            </Grid>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#161920"/>
                                <Setter Property="Foreground" Value="#DCE1EA"/>
                            </Trigger>
                            <Trigger Property="Tag" Value="Active">
                                <Setter TargetName="bd" Property="Background" Value="#191D25"/>
                                <Setter TargetName="ind" Property="Background" Value="#E2A03F"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                                <Setter Property="FontWeight" Value="Medium"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="GoldBtn" TargetType="Button">
            <Setter Property="Background" Value="#E2A03F"/>
            <Setter Property="Foreground" Value="#0E1014"/>
            <Setter Property="Height" Value="36"/>
            <Setter Property="Padding" Value="16,0"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="5">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#EEAE4F"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#C88A2E"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#20242D"/>
                                <Setter Property="Foreground" Value="#5E6675"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="GhostBtn" TargetType="Button">
            <Setter Property="Background" Value="#161920"/>
            <Setter Property="Foreground" Value="#D5DBE5"/>
            <Setter Property="BorderBrush" Value="#252A34"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Height" Value="30"/>
            <Setter Property="Padding" Value="11,0"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="4">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1E232D"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#363D4C"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                            <Trigger Property="Tag" Value="Selected">
                                <Setter TargetName="bd" Property="Background" Value="#262015"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#E2A03F"/>
                                <Setter Property="Foreground" Value="#F3C178"/>
                                <Setter Property="FontWeight" Value="Medium"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.4"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ScrollBar">
            <Setter Property="Width" Value="7"/>
            <Setter Property="MinWidth" Value="7"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ScrollBar">
                        <Grid Background="#0E1015" Width="7">
                            <Track x:Name="PART_Track" IsDirectionReversed="true">
                                <Track.Thumb>
                                    <Thumb>
                                        <Thumb.Template>
                                            <ControlTemplate TargetType="Thumb">
                                                <Border Background="#2A303D" CornerRadius="3" Margin="1"/>
                                            </ControlTemplate>
                                        </Thumb.Template>
                                    </Thumb>
                                </Track.Thumb>
                            </Track>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <ControlTemplate x:Key="ComboToggle" TargetType="ToggleButton">
            <Border x:Name="bd" Background="#161920" BorderBrush="#262B36" BorderThickness="1" CornerRadius="4">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="24"/>
                    </Grid.ColumnDefinitions>
                    <Path Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Center" Data="M 0 0 L 3.5 3.5 L 7 0 Z" Fill="#8A93A2"/>
                </Grid>
            </Border>
            <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter TargetName="bd" Property="BorderBrush" Value="#3B4354"/>
                </Trigger>
            </ControlTemplate.Triggers>
        </ControlTemplate>

        <Style TargetType="ComboBox">
            <Setter Property="Height" Value="28"/>
            <Setter Property="Foreground" Value="#E5E9F0"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBox">
                        <Grid>
                            <ToggleButton Template="{StaticResource ComboToggle}" Focusable="False"
                                          IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}"
                                          ClickMode="Press"/>
                            <ContentPresenter IsHitTestVisible="False" Content="{TemplateBinding SelectionBoxItem}"
                                              Margin="9,0,26,0" VerticalAlignment="Center" HorizontalAlignment="Left"/>
                            <Popup IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom" Focusable="False" AllowsTransparency="True">
                                <Border Background="#151820" BorderBrush="#2E3543" BorderThickness="1" CornerRadius="4" Margin="0,2,0,0"
                                        MinWidth="{TemplateBinding ActualWidth}" MaxHeight="230">
                                    <ScrollViewer>
                                        <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained"/>
                                    </ScrollViewer>
                                </Border>
                            </Popup>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ComboBoxItem">
            <Setter Property="Padding" Value="9,5"/>
            <Setter Property="Foreground" Value="#DCE1EA"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBoxItem">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsHighlighted" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#252B37"/>
                                <Setter Property="Foreground" Value="#E2A03F"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border BorderBrush="#1F232C" BorderThickness="1">
        <Grid>
            <Grid.RowDefinitions>
                <RowDefinition Height="36"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="28"/>
            </Grid.RowDefinitions>
            <Border x:Name="TitleBar" Grid.Row="0" Background="#0E1014" BorderBrush="#1C2028" BorderThickness="0,0,0,1" FlowDirection="LeftToRight">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center" Margin="14,0">
                        <TextBlock x:Name="TxtTitle" Text="GTA VI ARABIC" FontSize="12" FontWeight="SemiBold" Foreground="#DCE1EA" VerticalAlignment="Center"/>
                        <TextBlock Text="·" FontSize="12" Foreground="#4B5362" Margin="8,0" VerticalAlignment="Center"/>
                        <TextBlock x:Name="TxtVerTop" Text="v0.8" FontSize="11.5" Foreground="#E2A03F" VerticalAlignment="Center"/>
                    </StackPanel>

                    <Button x:Name="BtnLang" Grid.Column="1" Content="EN" Style="{StaticResource GhostBtn}" Height="22" Padding="9,0" FontSize="11" Margin="0,0,6,0" VerticalAlignment="Center"/>

                    <StackPanel Grid.Column="2" Orientation="Horizontal">
                        <Button x:Name="BtnMin" Content="—" Style="{StaticResource CapBtn}"/>
                        <Button x:Name="BtnMax" Content="□" Style="{StaticResource CapBtn}"/>
                        <Button x:Name="BtnClose" Content="✕" Style="{StaticResource CloseBtn}"/>
                    </StackPanel>
                </Grid>
            </Border>
            <Grid x:Name="BodyGrid" Grid.Row="1">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="196"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>
                <Border Grid.Column="0" Background="#0F1115" BorderBrush="#1C2028" BorderThickness="0,0,1,0">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <StackPanel Grid.Row="0" Margin="0,10,0,0">
                            <Button x:Name="NavPorts" Content="Ports" Style="{StaticResource NavBtn}" Tag="Active"/>
                            <Button x:Name="NavFonts" Content="Fonts" Style="{StaticResource NavBtn}"/>
                            <Button x:Name="NavSettings" Content="Port Settings" Style="{StaticResource NavBtn}"/>
                            <Button x:Name="NavUpdates" Content="Updates" Style="{StaticResource NavBtn}"/>
                        </StackPanel>

                        <Border Grid.Row="1" BorderBrush="#1C2028" BorderThickness="0,1,0,0" Padding="12,11">
                            <StackPanel>
                                <TextBlock x:Name="LblActivePort" Text="Target Port" FontSize="11" Foreground="#6E7889"/>
                                <TextBlock x:Name="TxtActivePortName" Text="None" FontSize="12.5" FontWeight="Medium" Foreground="#ECEFF4" Margin="0,2,0,9" TextTrimming="CharacterEllipsis" FlowDirection="LeftToRight"/>
                                <Button x:Name="BtnPlay" Content="Launch Game" Style="{StaticResource GoldBtn}" Height="38"/>
                            </StackPanel>
                        </Border>
                    </Grid>
                </Border>
                <Grid Grid.Column="1" Margin="20,16,20,14">
                    <Grid x:Name="ViewPorts" Visibility="Visible">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>
                        <Border Grid.Row="0" Background="#13161C" BorderBrush="#21252E" BorderThickness="1" CornerRadius="5" Padding="12,10" Margin="0,0,0,14">
                            <Grid>
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="10"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>

                                <Grid Grid.Row="0">
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="105"/>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="Auto"/>
                                    </Grid.ColumnDefinitions>
                                    <TextBlock x:Name="LblGameDir" Grid.Column="0" Text="Game Folder" FontSize="12" Foreground="#8A93A2" VerticalAlignment="Center"/>
                                    <Border Grid.Column="1" Background="#0D0F13" BorderBrush="#1F242D" BorderThickness="1" CornerRadius="4" Padding="9,5" Margin="0,0,8,0">
                                        <TextBlock x:Name="TxtGameDir" Text="—" FontSize="12" Foreground="#D5DBE5" TextTrimming="CharacterEllipsis" FlowDirection="LeftToRight"/>
                                    </Border>
                                    <Button x:Name="BtnBrowseGame" Grid.Column="2" Content="Browse" Style="{StaticResource GhostBtn}"/>
                                </Grid>

                                <Grid Grid.Row="2">
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="105"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <TextBlock x:Name="LblMode" Grid.Column="0" Text="Mode" FontSize="12" Foreground="#8A93A2" VerticalAlignment="Center"/>
                                    <StackPanel Grid.Column="1" Orientation="Horizontal">
                                        <Button x:Name="BtnModeFull" Content="Full Arabic" Style="{StaticResource GhostBtn}" Margin="0,0,6,0" Tag="Selected"/>
                                        <Button x:Name="BtnModeSubs" Content="Subtitles Only" Style="{StaticResource GhostBtn}" Margin="0,0,6,0"/>
                                        <Button x:Name="BtnModeOff"  Content="Off" Style="{StaticResource GhostBtn}"/>
                                    </StackPanel>
                                </Grid>
                            </Grid>
                        </Border>
                        <Grid Grid.Row="1" Margin="0,0,0,8">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock x:Name="TxtPortsHdr" Grid.Column="0" Text="Port Library" FontSize="14" FontWeight="SemiBold" VerticalAlignment="Center"/>
                            <Button x:Name="BtnAddCustomPort" Grid.Column="1" Content="+ Local Port" Style="{StaticResource GhostBtn}" Height="27"/>
                        </Grid>
                        <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto">
                            <StackPanel x:Name="PortsStack"/>
                        </ScrollViewer>
                        <Border x:Name="DlBar" Grid.Row="3" Background="#141820" BorderBrush="#262C38" BorderThickness="1" CornerRadius="5" Padding="12,8" Margin="0,10,0,0" Visibility="Collapsed">
                            <Grid>
                                <Grid.RowDefinitions>
                                    <RowDefinition Height="Auto"/>
                                    <RowDefinition Height="6"/>
                                    <RowDefinition Height="Auto"/>
                                </Grid.RowDefinitions>
                                <TextBlock x:Name="TxtDlLabel" Grid.Row="0" Text="Downloading..." FontSize="12" Foreground="#DCE1EA"/>
                                <ProgressBar x:Name="PrgDl" Grid.Row="2" Height="4" Minimum="0" Maximum="100" Value="0" Background="#222733" Foreground="#E2A03F" BorderThickness="0"/>
                            </Grid>
                        </Border>
                    </Grid>
                    <Grid x:Name="ViewFonts" Visibility="Collapsed">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                        </Grid.RowDefinitions>

                        <Grid Grid.Row="0" Margin="0,0,0,10">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock x:Name="TxtFontsHdr" Grid.Column="0" Text="Arabic Fonts" FontSize="14" FontWeight="SemiBold" VerticalAlignment="Center"/>
                            <StackPanel Grid.Column="1" Orientation="Horizontal">
                                <Button x:Name="BtnViewSlice" Content="Selected Font" Style="{StaticResource GhostBtn}" Height="27" Margin="0,0,6,0" Tag="Selected"/>
                                <Button x:Name="BtnViewAll"   Content="Compare All" Style="{StaticResource GhostBtn}" Height="27" Margin="0,0,10,0"/>
                                <Button x:Name="BtnImportFont" Content="+ Import Font" Style="{StaticResource GoldBtn}" Height="27" Padding="12,0" FontSize="12"/>
                            </StackPanel>
                        </Grid>

                        <Grid Grid.Row="1">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="210"/>
                                <ColumnDefinition Width="14"/>
                                <ColumnDefinition Width="*"/>
                            </Grid.ColumnDefinitions>

                            <Border Grid.Column="0" Background="#12151B" BorderBrush="#21252E" BorderThickness="1" CornerRadius="5" Padding="6">
                                <ScrollViewer VerticalScrollBarVisibility="Auto">
                                    <StackPanel x:Name="FontsStack"/>
                                </ScrollViewer>
                            </Border>

                            <Border Grid.Column="2" Background="#0E1015" BorderBrush="#21252E" BorderThickness="1" CornerRadius="5" Padding="12">
                                <Image x:Name="ImgFontView" Stretch="Uniform" RenderOptions.BitmapScalingMode="HighQuality"/>
                            </Border>
                        </Grid>
                    </Grid>
                    <Grid x:Name="ViewSettings" Visibility="Collapsed">
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                        </Grid.RowDefinitions>

                        <Grid Grid.Row="0" Margin="0,0,0,10">
                            <Grid.ColumnDefinitions>
                                <ColumnDefinition Width="Auto"/>
                                <ColumnDefinition Width="16"/>
                                <ColumnDefinition Width="220"/>
                                <ColumnDefinition Width="*"/>
                                <ColumnDefinition Width="Auto"/>
                            </Grid.ColumnDefinitions>
                            <TextBlock x:Name="TxtSetHdr" Grid.Column="0" Text="Port Settings" FontSize="14" FontWeight="SemiBold" VerticalAlignment="Center"/>
                            <Grid Grid.Column="2">
                                <TextBox x:Name="TxtSearchSet" Height="28" Background="#13161C" Foreground="#ECEFF4" CaretBrush="#E2A03F" BorderBrush="#262B36" BorderThickness="1" Padding="8,4" FontSize="12" VerticalContentAlignment="Center"/>
                                <TextBlock x:Name="TxtSearchHint" Text="Filter..." IsHitTestVisible="False" FontSize="11.5" Foreground="#596273" VerticalAlignment="Center" Margin="10,0"/>
                            </Grid>
                            <StackPanel Grid.Column="4" Orientation="Horizontal">
                                <Button x:Name="BtnResetSet" Content="Reset Defaults" Style="{StaticResource GhostBtn}" Height="28" Margin="0,0,6,0"/>
                                <Button x:Name="BtnOpenIni"  Content="Open INI" Style="{StaticResource GhostBtn}" Height="28"/>
                            </StackPanel>
                        </Grid>

                        <WrapPanel x:Name="CatBar" Grid.Row="1" Orientation="Horizontal" Margin="0,0,0,10">
                            <Button x:Name="CatAll"     Content="All" Style="{StaticResource GhostBtn}" Height="26" Margin="0,0,5,4" Tag="Selected"/>
                            <Button x:Name="CatLaunch"  Content="Launch" Style="{StaticResource GhostBtn}" Height="26" Margin="0,0,5,4"/>
                            <Button x:Name="CatDisplay" Content="Display" Style="{StaticResource GhostBtn}" Height="26" Margin="0,0,5,4"/>
                            <Button x:Name="CatLight"   Content="Lighting" Style="{StaticResource GhostBtn}" Height="26" Margin="0,0,5,4"/>
                            <Button x:Name="CatShadow"  Content="Shadows" Style="{StaticResource GhostBtn}" Height="26" Margin="0,0,5,4"/>
                            <Button x:Name="CatWorld"   Content="World" Style="{StaticResource GhostBtn}" Height="26" Margin="0,0,5,4"/>
                        </WrapPanel>

                        <Border Grid.Row="2" Background="#11141A" BorderBrush="#21252E" BorderThickness="1" CornerRadius="5">
                            <ScrollViewer VerticalScrollBarVisibility="Auto">
                                <StackPanel x:Name="SettingsStack" Margin="4"/>
                            </ScrollViewer>
                        </Border>
                    </Grid>
                    <StackPanel x:Name="ViewUpdates" Visibility="Collapsed">
                        <TextBlock x:Name="TxtUpdHdr" Text="Updates" FontSize="14" FontWeight="SemiBold" Margin="0,0,0,10"/>
                        <Border Background="#13161C" BorderBrush="#21252E" BorderThickness="1" CornerRadius="5" Padding="16">
                            <StackPanel>
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="Auto"/>
                                    </Grid.ColumnDefinitions>
                                    <StackPanel Grid.Column="0">
                                        <TextBlock x:Name="LblCurVer" Text="Installed Build" FontSize="11.5" Foreground="#8A93A2"/>
                                        <TextBlock x:Name="TxtCurVer" Text="v0.8" FontSize="17" FontWeight="SemiBold" Foreground="#E2A03F" Margin="0,2,0,0" FlowDirection="LeftToRight"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                                        <Button x:Name="BtnCheckUpd" Content="Check Updates" Style="{StaticResource GhostBtn}" Height="32" Margin="0,0,8,0"/>
                                        <Button x:Name="BtnInstallUpd" Content="Download &amp; Install" Style="{StaticResource GoldBtn}" Height="32" IsEnabled="False"/>
                                    </StackPanel>
                                </Grid>
                                <TextBlock x:Name="TxtUpdStatus" Text="—" FontSize="12.5" Foreground="#C8D0DC" Margin="0,12,0,0" TextWrapping="Wrap"/>
                                <ProgressBar x:Name="PrgUpd" Height="4" Margin="0,10,0,0" Background="#202530" Foreground="#E2A03F" BorderThickness="0" IsIndeterminate="True" Visibility="Collapsed"/>
                            </StackPanel>
                        </Border>
                    </StackPanel>

                </Grid>
            </Grid>
            <Border x:Name="FooterBar" Grid.Row="2" Background="#0E1014" BorderBrush="#1C2028" BorderThickness="0,1,0,0" Padding="14,0">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <TextBlock x:Name="TxtStatus" Grid.Column="0" Text="Ready" FontSize="11.5" Foreground="#8A93A2" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                    <TextBlock Grid.Column="1" Text="Tetn_5  ·  github.com/Tetn5/GTA6-Arabic" FontSize="11" Foreground="#4E5666" VerticalAlignment="Center" FlowDirection="LeftToRight"/>
                </Grid>
            </Border>
        </Grid>
    </Border>
</Window>
"@

$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))

$Names = @(
    "TitleBar","TxtTitle","TxtVerTop","BtnLang","BtnMin","BtnMax","BtnClose",
    "BodyGrid","NavPorts","NavFonts","NavSettings","NavUpdates","LblActivePort","TxtActivePortName","BtnPlay",
    "ViewPorts","ViewFonts","ViewSettings","ViewUpdates",
    "LblGameDir","TxtGameDir","BtnBrowseGame","LblMode","BtnModeFull","BtnModeSubs","BtnModeOff",
    "TxtPortsHdr","BtnAddCustomPort","PortsStack","DlBar","TxtDlLabel","PrgDl",
    "TxtFontsHdr","BtnViewSlice","BtnViewAll","BtnImportFont","FontsStack","ImgFontView",
    "TxtSetHdr","TxtSearchSet","TxtSearchHint","BtnResetSet","BtnOpenIni","CatBar","CatAll","CatLaunch","CatDisplay","CatLight","CatShadow","CatWorld","SettingsStack",
    "TxtUpdHdr","LblCurVer","TxtCurVer","BtnCheckUpd","BtnInstallUpd","TxtUpdStatus","PrgUpd",
    "FooterBar","TxtStatus"
)
$UI = @{}
foreach ($n in $Names) {
    $c = $win.FindName($n)
    if (-not $c) { throw "Missing XAML control: $n" }
    $UI[$n] = $c
}

$InitCfg = Read-Cfg
$Discovered = Discover-Ports $InitCfg
$ActiveId = if ($InitCfg["active_port"] -and $Discovered.ContainsKey($InitCfg["active_port"])) {
    $InitCfg["active_port"]
} elseif ($Discovered.Count -gt 0) {
    @($Discovered.Keys)[0]
} else { "" }

$VerFile = Join-Path $RootDir "version.txt"
$LocalVerStr = if (Test-Path $VerFile) { (Get-Content $VerFile -Raw).Trim() } else { "v0.8" }
if (-not $LocalVerStr) { $LocalVerStr = "v0.8" }

$SchemaList = if (Test-Path $SchemaPath) { Get-Content $SchemaPath -Raw -Encoding UTF8 | ConvertFrom-Json } else { @() }

$App = [hashtable]::Synchronized(@{
    Cfg         = $InitCfg
    Ports       = $Discovered
    ActivePort  = $ActiveId
    GameDir     = Find-GameDir $InitCfg
    Ver         = $LocalVerStr
    Lang        = if ($InitCfg["ui_lang"] -in @("ar","en")) { $InitCfg["ui_lang"] } else { "ar" }
    Mode        = if ($InitCfg["mode"] -in @("full","subs","disabled")) { $InitCfg["mode"] } else { "full" }
    Font        = if ($InitCfg["font"]) { $InitCfg["font"] } else { "ibm_plex" }
    FontFullCmp = $false
    SetCat      = "all"
    LatestTag   = ""
    Downloading = $false
    FullBmp     = $null
})

$PreviewPath = Join-Path $RootDir "font_preview.png"
if (Test-Path $PreviewPath) {
    try {
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.UriSource = New-Object System.Uri($PreviewPath)
        $bmp.EndInit()
        $bmp.Freeze()
        $App.FullBmp = $bmp
    } catch {}
}

function L([string]$k) { return $I18N[$App.Lang][$k] }

function Save-AppCfg {
    $App.Cfg["ui_lang"]     = $App.Lang
    $App.Cfg["mode"]        = $App.Mode
    $App.Cfg["font"]        = $App.Font
    $App.Cfg["active_port"] = $App.ActivePort
    $App.Cfg["game_dir"]    = $App.GameDir
    foreach ($kv in $App.Ports.GetEnumerator()) {
        if ($kv.Key -like "custom:*") {
            $cn = $kv.Key.Substring(7)
            $App.Cfg["custom_port_$cn"] = $kv.Value
        } else {
            $App.Cfg["port_path_$($kv.Key)"] = $kv.Value
        }
    }
    Write-Cfg $App.Cfg
}

function Get-ActivePortDir {
    if ($App.ActivePort -and $App.Ports.ContainsKey($App.ActivePort)) { return $App.Ports[$App.ActivePort] }
    return ""
}

function Get-PortDisplayName([string]$id) {
    if (-not $id) { return (L "NoneActive") }
    if ($id -like "custom:*") { return $id.Substring(7) }
    foreach ($p in $PORT_CATALOG) { if ($p.Id -eq $id) { return $p.Name } }
    return $id
}

function Load-BitmapSafe([string]$path) {
    if (-not $path -or -not (Test-Path $path)) { return $null }
    try {
        $b = New-Object System.Windows.Media.Imaging.BitmapImage
        $b.BeginInit()
        $b.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $b.UriSource = New-Object System.Uri($path)
        $b.EndInit()
        $b.Freeze()
        return $b
    } catch { return $null }
}

function Render-PortsList {
    $UI["PortsStack"].Children.Clear()
    $bc = [System.Windows.Media.BrushConverter]::new()
    $entries = @()
    foreach ($p in $PORT_CATALOG) { $entries += $p }
    foreach ($k in ($App.Ports.Keys | Sort-Object)) {
        if ($k -like "custom:*") {
            $cname = $k.Substring(7)
            $entries += @{ Id = $k; Name = $cname; Repo = $App.Ports[$k]; Tags = "Local Port"; IsCustom = $true }
        }
    }

    foreach ($entry in $entries) {
        $portId = $entry.Id
        $installedPath = if ($App.Ports.ContainsKey($portId)) { $App.Ports[$portId] } else { "" }
        $isInstalled = ($installedPath -ne "" -and (Test-Path $installedPath))
        $isActive = ($isInstalled -and ($App.ActivePort -eq $portId))

        $card = New-Object System.Windows.Controls.Border
        $card.Background = $bc.ConvertFromString($(if ($isActive) { "#171A21" } else { "#12151B" }))
        $card.BorderBrush = $bc.ConvertFromString($(if ($isActive) { "#E2A03F" } else { "#21252E" }))
        $card.BorderThickness = New-Object System.Windows.Thickness(1)
        $card.CornerRadius = New-Object System.Windows.CornerRadius(5)
        $card.Padding = New-Object System.Windows.Thickness(12, 10, 12, 10)
        $card.Margin = New-Object System.Windows.Thickness(0, 0, 0, 7)

        $grid = New-Object System.Windows.Controls.Grid
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(44)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(12)
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $c3 = New-Object System.Windows.Controls.ColumnDefinition; $c3.Width = [System.Windows.GridLength]::Auto
        [void]$grid.ColumnDefinitions.Add($c0); [void]$grid.ColumnDefinitions.Add($c1); [void]$grid.ColumnDefinitions.Add($c2); [void]$grid.ColumnDefinitions.Add($c3)
        $avaBorder = New-Object System.Windows.Controls.Border
        $avaBorder.Width = 42; $avaBorder.Height = 42
        $avaBorder.CornerRadius = New-Object System.Windows.CornerRadius(5)
        $avaBorder.Background = $bc.ConvertFromString("#1D222C")
        $avaBorder.ClipToBounds = $true
        $iconFile = Join-Path $IconsDir "$($portId -replace '^custom:','').png"
        $bmpIcon = Load-BitmapSafe $iconFile
        if ($bmpIcon) {
            $img = New-Object System.Windows.Controls.Image
            $img.Source = $bmpIcon
            $img.Stretch = "UniformToFill"
            [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($img, [System.Windows.Media.BitmapScalingMode]::HighQuality)
            $avaBorder.Child = $img
        } else {
            $iniTxt = New-Object System.Windows.Controls.TextBlock
            $iniTxt.Text = $entry.Name.Substring(0, [Math]::Min(2, $entry.Name.Length)).ToUpper()
            $iniTxt.FontSize = 14; $iniTxt.FontWeight = "Bold"
            $iniTxt.Foreground = $bc.ConvertFromString("#E2A03F")
            $iniTxt.HorizontalAlignment = "Center"; $iniTxt.VerticalAlignment = "Center"
            $avaBorder.Child = $iniTxt
        }
        [System.Windows.Controls.Grid]::SetColumn($avaBorder, 0)
        [void]$grid.Children.Add($avaBorder)
        $info = New-Object System.Windows.Controls.StackPanel
        $info.VerticalAlignment = "Center"

        $titleRow = New-Object System.Windows.Controls.StackPanel
        $titleRow.Orientation = "Horizontal"

        $tName = New-Object System.Windows.Controls.TextBlock
        $tName.Text = $entry.Name
        $tName.FontSize = 13.5; $tName.FontWeight = "SemiBold"
        $tName.Foreground = $bc.ConvertFromString("#F1F4F9")
        $tName.FlowDirection = "LeftToRight"
        [void]$titleRow.Children.Add($tName)

        $tRepo = New-Object System.Windows.Controls.TextBlock
        $tRepo.Text = $entry.Repo
        $tRepo.FontSize = 11.5
        $tRepo.Foreground = $bc.ConvertFromString("#6E7889")
        $tRepo.Margin = New-Object System.Windows.Thickness(8, 2, 8, 0)
        $tRepo.FlowDirection = "LeftToRight"
        [void]$titleRow.Children.Add($tRepo)

        [void]$info.Children.Add($titleRow)

        $subTxt = New-Object System.Windows.Controls.TextBlock
        $subTxt.Text = if ($isInstalled) { $installedPath } else { $entry.Tags }
        $subTxt.FontSize = 11.5
        $subTxt.Foreground = $bc.ConvertFromString($(if ($isInstalled) { "#8A93A2" } else { "#5F6878" }))
        $subTxt.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
        $subTxt.TextTrimming = "CharacterEllipsis"
        $subTxt.FlowDirection = "LeftToRight"
        [void]$info.Children.Add($subTxt)

        [System.Windows.Controls.Grid]::SetColumn($info, 2)
        [void]$grid.Children.Add($info)
        $acts = New-Object System.Windows.Controls.StackPanel
        $acts.Orientation = "Horizontal"
        $acts.VerticalAlignment = "Center"

        if ($isInstalled) {
            if ($isActive) {
                $actTag = New-Object System.Windows.Controls.Button
                $actTag.Content = L "ActiveTag"
                $actTag.Style = $win.FindResource("GhostBtn")
                $actTag.Tag = "Selected"
                $actTag.Margin = New-Object System.Windows.Thickness(4,0,4,0)
                [void]$acts.Children.Add($actTag)
            } else {
                $btnAct = New-Object System.Windows.Controls.Button
                $btnAct.Content = L "Activate"
                $btnAct.Style = $win.FindResource("GoldBtn")
                $btnAct.Height = 30
                $btnAct.Padding = New-Object System.Windows.Thickness(12,0,12,0)
                $btnAct.FontSize = 12
                $btnAct.Margin = New-Object System.Windows.Thickness(4,0,4,0)
                $btnAct.Tag = $portId
                $btnAct.Add_Click({
                    $id = [string]$this.Tag
                    $App.ActivePort = $id
                    Save-AppCfg
                    [void](Sync-PortMod $App.Ports[$id] $App.Mode $App.Font -FullCopy)
                    Refresh-All
                    $UI["TxtStatus"].Text = "$(L 'Activated') $(Get-PortDisplayName $id)"
                })
                [void]$acts.Children.Add($btnAct)
            }

            $btnDir = New-Object System.Windows.Controls.Button
            $btnDir.Content = L "OpenDir"
            $btnDir.Style = $win.FindResource("GhostBtn")
            $btnDir.Margin = New-Object System.Windows.Thickness(4,0,0,0)
            $btnDir.Tag = $installedPath
            $btnDir.Add_Click({ Start-Process explorer.exe ([string]$this.Tag) })
            [void]$acts.Children.Add($btnDir)
        } else {
            if (-not $entry.IsCustom) {
                $btnDl = New-Object System.Windows.Controls.Button
                $btnDl.Content = L "Download"
                $btnDl.Style = $win.FindResource("GoldBtn")
                $btnDl.Height = 30
                $btnDl.Padding = New-Object System.Windows.Thickness(13,0,13,0)
                $btnDl.FontSize = 12
                $btnDl.IsEnabled = (-not $App.Downloading)
                $btnDl.Margin = New-Object System.Windows.Thickness(4,0,4,0)
                $btnDl.Tag = $entry
                $btnDl.Add_Click({ Start-PortDownload $this.Tag })
                [void]$acts.Children.Add($btnDl)
            }
            $btnLoc = New-Object System.Windows.Controls.Button
            $btnLoc.Content = L "Locate"
            $btnLoc.Style = $win.FindResource("GhostBtn")
            $btnLoc.Margin = New-Object System.Windows.Thickness(4,0,0,0)
            $btnLoc.Tag = $portId
            $btnLoc.Add_Click({
                $id = [string]$this.Tag
                $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
                if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                    $App.Ports[$id] = $dlg.SelectedPath
                    $App.ActivePort = $id
                    Save-AppCfg
                    [void](Sync-PortMod $dlg.SelectedPath $App.Mode $App.Font -FullCopy)
                    Refresh-All
                    $UI["TxtStatus"].Text = "$(L 'Activated') $(Get-PortDisplayName $id)"
                }
            })
            [void]$acts.Children.Add($btnLoc)
        }

        [System.Windows.Controls.Grid]::SetColumn($acts, 3)
        [void]$grid.Children.Add($acts)

        $card.Child = $grid
        [void]$UI["PortsStack"].Children.Add($card)
    }
}

function Start-PortDownload($entry) {
    if ($App.Downloading) { return }
    $App.Downloading = $true
    $UI["DlBar"].Visibility = "Visible"
    $UI["PrgDl"].IsIndeterminate = $true
    $UI["TxtDlLabel"].Text = "$(L 'Downloading') $($entry.Name) ($($entry.Repo))..."
    Render-PortsList

    $shared = [hashtable]::Synchronized(@{ Pct = 0; Msg = ""; Done = $false; Err = ""; OutDir = (Join-Path $PortsRoot $entry.Id) })
    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $ps = [powershell]::Create().AddScript({
        param($repo, $hint, $destDir, $sh)
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $hdr = @{ "User-Agent" = "GTA6-Arabic-Launcher" }
            $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers $hdr
            $assets = @($rel.assets | Where-Object { $_.name -like "*.zip" -and $_.name -notlike "*linux*" -and $_.name -notlike "*UPDATE*" })
            $pick = $assets | Where-Object { $_.name -like "*$hint*" } | Select-Object -First 1
            if (-not $pick) { $pick = $assets | Select-Object -First 1 }
            if (-not $pick) { throw "No Windows .zip release asset found in $repo" }

            $tmpZip = Join-Path $env:TEMP "port_$($repo -replace '/','_').zip"
            $req = [System.Net.HttpWebRequest]::Create($pick.browser_download_url)
            $req.UserAgent = "GTA6-Arabic-Launcher"
            $resp = $req.GetResponse()
            $total = $resp.ContentLength
            $inStream = $resp.GetResponseStream()
            $outStream = [IO.File]::Create($tmpZip)
            $buf = New-Object byte[] 65536
            $readTotal = 0L
            while (($r = $inStream.Read($buf, 0, $buf.Length)) -gt 0) {
                $outStream.Write($buf, 0, $r)
                $readTotal += $r
                if ($total -gt 0) {
                    $sh.Pct = [int](($readTotal * 100) / $total)
                    $mb1 = [Math]::Round($readTotal / 1MB, 1)
                    $mb2 = [Math]::Round($total / 1MB, 1)
                    $sh.Msg = "$($pick.name)  ($mb1 / $mb2 MB)"
                }
            }
            $outStream.Close(); $inStream.Close(); $resp.Close()

            $sh.Pct = 100
            $sh.Msg = "EXTRACT"
            $tmpExt = Join-Path $env:TEMP "port_ext_$([guid]::NewGuid().ToString('N'))"
            [System.IO.Compression.ZipFile]::ExtractToDirectory($tmpZip, $tmpExt)
            if (Test-Path $destDir) { Remove-Item $destDir -Recurse -Force }
            New-Item -ItemType Directory -Force -Path $destDir | Out-Null
            $top = @(Get-ChildItem $tmpExt)
            $copyFrom = if ($top.Count -eq 1 -and $top[0].PSIsContainer) { $top[0].FullName } else { $tmpExt }
            Copy-Item "$copyFrom\*" $destDir -Recurse -Force
            Remove-Item $tmpZip -Force -ErrorAction SilentlyContinue
            Remove-Item $tmpExt -Recurse -Force -ErrorAction SilentlyContinue
        } catch {
            $sh.Err = $_.Exception.Message
        } finally {
            $sh.Done = $true
        }
    }).AddArgument($entry.Repo).AddArgument($entry.AssetHint).AddArgument($shared.OutDir).AddArgument($shared)
    $ps.Runspace = $rs
    $handle = $ps.BeginInvoke()

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Tag = @{ Ps = $ps; Rs = $rs; Handle = $handle; Shared = $shared; Entry = $entry }
    $timer.Add_Tick({
        $ctx = $this.Tag
        $sh = $ctx.Shared
        if ($sh.Msg -eq "EXTRACT") {
            $UI["PrgDl"].IsIndeterminate = $true
            $UI["TxtDlLabel"].Text = L "Extracting"
        } elseif ($sh.Msg) {
            $UI["PrgDl"].IsIndeterminate = $false
            $UI["PrgDl"].Value = $sh.Pct
            $UI["TxtDlLabel"].Text = "$($ctx.Entry.Name): $($sh.Msg)"
        }
        if ($sh.Done) {
            $this.Stop()
            try { [void]$ctx.Ps.EndInvoke($ctx.Handle) } catch {}
            $ctx.Ps.Dispose(); $ctx.Rs.Close(); $ctx.Rs.Dispose()
            $App.Downloading = $false
            $UI["DlBar"].Visibility = "Collapsed"
            if ($sh.Err) {
                $UI["TxtStatus"].Text = "Error: $($sh.Err)"
            } else {
                $id = $ctx.Entry.Id
                $App.Ports[$id] = $sh.OutDir
                $App.ActivePort = $id
                Save-AppCfg
                [void](Sync-PortMod $sh.OutDir $App.Mode $App.Font -FullCopy)
                $UI["TxtStatus"].Text = "$(L 'Activated') $($ctx.Entry.Name)"
            }
            Refresh-All
        }
    })
    $timer.Start()
}

function Update-FontPreviewImage {
    if (-not $App.FullBmp) { return }
    $UI["BtnViewSlice"].Tag = if (-not $App.FontFullCmp) { "Selected" } else { "" }
    $UI["BtnViewAll"].Tag   = if ($App.FontFullCmp) { "Selected" } else { "" }

    if (-not $App.FontFullCmp -and $FONT_META.ContainsKey($App.Font)) {
        $y = $FONT_META[$App.Font].CropY
        $rect = New-Object System.Windows.Int32Rect(44, $y, 1192, 196)
        $UI["ImgFontView"].Source = New-Object System.Windows.Media.Imaging.CroppedBitmap($App.FullBmp, $rect)
    } else {
        $rect = New-Object System.Windows.Int32Rect(36, 128, 1208, 826)
        $UI["ImgFontView"].Source = New-Object System.Windows.Media.Imaging.CroppedBitmap($App.FullBmp, $rect)
    }
}

function Render-FontsList {
    $UI["FontsStack"].Children.Clear()
    $bc = [System.Windows.Media.BrushConverter]::new()
    $fontsDir = Join-Path $LocalModsDir "arabic_data\fonts"
    if (-not (Test-Path $fontsDir)) { return }

    foreach ($f in (Get-ChildItem $fontsDir -Filter "ar_font_*.bin" | Sort-Object Name)) {
        $id = $f.BaseName -replace '^ar_font_',''
        $title = if ($FONT_META.ContainsKey($id)) { $FONT_META[$id].Title } else { ($id -replace '_',' ').ToUpper() }
        $isAct = ($App.Font -eq $id)

        $btn = New-Object System.Windows.Controls.Button
        $btn.Style = $win.FindResource("GhostBtn")
        $btn.Height = 36
        $btn.Margin = New-Object System.Windows.Thickness(0, 0, 0, 5)
        $btn.HorizontalContentAlignment = "Stretch"
        $btn.Tag = if ($isAct) { "Selected" } else { "" }
        $btn.DataContext = $id

        $g = New-Object System.Windows.Controls.Grid
        $g.FlowDirection = "LeftToRight"
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = $title
        $t.FontSize = 12.5
        $t.VerticalAlignment = "Center"
        [void]$g.Children.Add($t)

        $btn.Content = $g
        $btn.Add_Click({
            $fid = [string]$this.DataContext
            $App.Font = $fid
            Save-AppCfg
            $pd = Get-ActivePortDir
            if ($pd) { [void](Sync-PortMod $pd $App.Mode $App.Font) }
            Render-FontsList
            Update-FontPreviewImage
            $UI["TxtStatus"].Text = "$(L 'FontApplied') $fid"
        })
        [void]$UI["FontsStack"].Children.Add($btn)
    }
    Update-FontPreviewImage
}

function Read-PortValues {
    $vals = @{}
    foreach ($it in $SchemaList) {
        $vals[$it.key] = $it.choices[0]
    }
    foreach ($it in ($SchemaList | Where-Object { $_.target -ne "ini" })) {
        $ck = "launch_$($it.key)"
        if ($App.Cfg[$ck]) { $vals[$it.key] = $App.Cfg[$ck] }
    }
    $ini = Find-SettingsIni (Get-ActivePortDir)
    if ($ini -and (Test-Path $ini)) {
        foreach ($line in Get-Content $ini) {
            if ($line -match '^\s*([^;#=\[\]]+?)\s*=\s*([^;#]+)$') {
                $k = $matches[1].Trim()
                $v = $matches[2].Trim()
                if ($vals.ContainsKey($k)) { $vals[$k] = $v }
            }
        }
    }
    return $vals
}

function Write-SingleSetting($item, [string]$newVal) {
    if ($item.target -ne "ini") {
        $App.Cfg["launch_$($item.key)"] = $newVal
        Save-AppCfg
        $UI["TxtStatus"].Text = "$(L 'Saved') $($item.key) = $newVal"
        return
    }
    $ini = Find-SettingsIni (Get-ActivePortDir)
    if (-not $ini) { return }
    $raw = if (Test-Path $ini) { Get-Content $ini -Raw } else { "[picture]`r`n" }
    $esc = [regex]::Escape($item.key)
    if ($raw -match "(?m)^\s*$esc\s*=") {
        $raw = [regex]::Replace($raw, "(?m)^\s*$esc\s*=.*", "$($item.key) = $newVal")
    } else {
        $raw = $raw.TrimEnd() + "`r`n$($item.key) = $newVal`r`n"
    }
    Set-Content -LiteralPath $ini -Value $raw -NoNewline -Encoding UTF8
    $UI["TxtStatus"].Text = "$(L 'Saved') $($item.key) = $newVal"
}

function Render-SettingsTable {
    $UI["SettingsStack"].Children.Clear()
    $bc = [System.Windows.Media.BrushConverter]::new()
    $vals = Read-PortValues
    $q = $UI["TxtSearchSet"].Text.Trim().ToLowerInvariant()
    $isAr = ($App.Lang -eq "ar")

    $idx = 0
    foreach ($it in $SchemaList) {
        if ($App.SetCat -ne "all" -and $it.cat -ne $App.SetCat) { continue }
        $lbl = if ($isAr) { $it.label_ar } else { $it.label_en }
        if ($q -and ($lbl.ToLowerInvariant() -notlike "*$q*") -and ($it.key.ToLowerInvariant() -notlike "*$q*")) { continue }

        $row = New-Object System.Windows.Controls.Border
        $row.Background = $bc.ConvertFromString($(if ($idx % 2 -eq 0) { "#14171E" } else { "#11141A" }))
        $row.CornerRadius = New-Object System.Windows.CornerRadius(4)
        $row.Padding = New-Object System.Windows.Thickness(12, 6, 12, 6)
        $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, 2)

        $g = New-Object System.Windows.Controls.Grid
        $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(185)
        [void]$g.ColumnDefinitions.Add($c0); [void]$g.ColumnDefinitions.Add($c1)

        $sp = New-Object System.Windows.Controls.StackPanel
        $sp.Orientation = "Horizontal"
        $sp.VerticalAlignment = "Center"

        $t1 = New-Object System.Windows.Controls.TextBlock
        $t1.Text = $lbl
        $t1.FontSize = 12.5
        $t1.Foreground = $bc.ConvertFromString("#E5E9F0")
        [void]$sp.Children.Add($t1)

        $t2 = New-Object System.Windows.Controls.TextBlock
        $t2.Text = $it.key
        $t2.FontSize = 11
        $t2.Foreground = $bc.ConvertFromString("#596273")
        $t2.Margin = New-Object System.Windows.Thickness(8, 1, 8, 0)
        $t2.FlowDirection = "LeftToRight"
        [void]$sp.Children.Add($t2)

        [System.Windows.Controls.Grid]::SetColumn($sp, 0)
        [void]$g.Children.Add($sp)

        $cmb = New-Object System.Windows.Controls.ComboBox
        $cmb.FlowDirection = "LeftToRight"
        $curVal = $vals[$it.key]
        foreach ($ch in $it.choices) {
            $ci = New-Object System.Windows.Controls.ComboBoxItem
            $ci.Content = [string]$ch
            [void]$cmb.Items.Add($ci)
            if ([string]$ch -ieq [string]$curVal) { $cmb.SelectedItem = $ci }
        }
        if ($cmb.SelectedIndex -lt 0 -and $cmb.Items.Count -gt 0) { $cmb.SelectedIndex = 0 }
        $cmb.Tag = $it
        $cmb.Add_SelectionChanged({
            if ($this.SelectedItem) {
                Write-SingleSetting $this.Tag ([string]$this.SelectedItem.Content)
            }
        })
        [System.Windows.Controls.Grid]::SetColumn($cmb, 1)
        [void]$g.Children.Add($cmb)

        $row.Child = $g
        [void]$UI["SettingsStack"].Children.Add($row)
        $idx++
    }
}

function Refresh-All {
    $isAr = ($App.Lang -eq "ar")
    $dir = if ($isAr) { [System.Windows.FlowDirection]::RightToLeft } else { [System.Windows.FlowDirection]::LeftToRight }
    $UI["BodyGrid"].FlowDirection = $dir
    $UI["FooterBar"].FlowDirection = $dir

    $win.Title                    = L "Title"
    $UI["TxtTitle"].Text          = L "Title"
    $UI["TxtVerTop"].Text         = $App.Ver
    $UI["BtnLang"].Content        = L "LangBtn"
    $UI["NavPorts"].Content       = L "NavPorts"
    $UI["NavFonts"].Content       = L "NavFonts"
    $UI["NavSettings"].Content    = L "NavSettings"
    $UI["NavUpdates"].Content     = L "NavUpdates"
    $UI["LblActivePort"].Text     = L "ActiveLbl"
    $UI["TxtActivePortName"].Text = Get-PortDisplayName $App.ActivePort
    $UI["BtnPlay"].Content        = L "Play"

    $UI["LblGameDir"].Text        = L "GameDir"
    $UI["TxtGameDir"].Text        = if ($App.GameDir) { $App.GameDir } else { "—" }
    $UI["BtnBrowseGame"].Content  = L "Browse"
    $UI["LblMode"].Text           = L "ModeLbl"
    $UI["BtnModeFull"].Content    = L "ModeFull"
    $UI["BtnModeSubs"].Content    = L "ModeSubs"
    $UI["BtnModeOff"].Content     = L "ModeOff"
    $UI["BtnModeFull"].Tag        = if ($App.Mode -eq "full") { "Selected" } else { "" }
    $UI["BtnModeSubs"].Tag        = if ($App.Mode -eq "subs") { "Selected" } else { "" }
    $UI["BtnModeOff"].Tag         = if ($App.Mode -eq "disabled") { "Selected" } else { "" }

    $UI["TxtPortsHdr"].Text       = L "PortsHdr"
    $UI["BtnAddCustomPort"].Content = L "AddCustom"

    $UI["TxtFontsHdr"].Text       = L "FontsHdr"
    $UI["BtnViewSlice"].Content   = L "ViewSlice"
    $UI["BtnViewAll"].Content     = L "ViewAll"
    $UI["BtnImportFont"].Content  = L "ImportFont"

    $UI["TxtSetHdr"].Text         = "$((L 'SetHdr')) ($($SchemaList.Count))"
    $UI["TxtSearchHint"].Text     = L "SearchPh"
    $UI["TxtSearchHint"].Visibility = if ($UI["TxtSearchSet"].Text) { "Collapsed" } else { "Visible" }
    $UI["BtnResetSet"].Content    = L "ResetDef"
    $UI["BtnOpenIni"].Content     = L "OpenIni"
    $UI["CatAll"].Content         = L "CatAll"
    $UI["CatLaunch"].Content      = L "CatLaunch"
    $UI["CatDisplay"].Content     = L "CatDisplay"
    $UI["CatLight"].Content       = L "CatLight"
    $UI["CatShadow"].Content      = L "CatShadow"
    $UI["CatWorld"].Content       = L "CatWorld"

    $UI["TxtUpdHdr"].Text         = L "UpdHdr"
    $UI["LblCurVer"].Text         = L "CurVer"
    $UI["TxtCurVer"].Text         = $App.Ver
    $UI["BtnCheckUpd"].Content    = L "CheckUpd"
    $UI["BtnInstallUpd"].Content  = L "InstallUpd"
    if (-not $App.LatestTag) { $UI["TxtUpdStatus"].Text = L "UpdIdle" }
    if ($UI["TxtStatus"].Text -in @("Ready","جاهز","")) { $UI["TxtStatus"].Text = L "Ready" }

    Render-PortsList
    Render-FontsList
    if ($UI["ViewSettings"].Visibility -eq "Visible") { Render-SettingsTable }
}

function Switch-View($viewName, $navBtn) {
    foreach ($v in @("ViewPorts","ViewFonts","ViewSettings","ViewUpdates")) {
        $UI[$v].Visibility = if ($v -eq $viewName) { "Visible" } else { "Collapsed" }
    }
    foreach ($n in @("NavPorts","NavFonts","NavSettings","NavUpdates")) {
        $UI[$n].Tag = if ($UI[$n] -eq $navBtn) { "Active" } else { "" }
    }
    if ($viewName -eq "ViewSettings") { Render-SettingsTable }
}

$UI["TitleBar"].Add_MouseLeftButtonDown({
    if ($_.ClickCount -eq 2) { $win.WindowState = if ($win.WindowState -eq "Maximized") { "Normal" } else { "Maximized" } }
    else { $win.DragMove() }
})
$UI["BtnMin"].Add_Click({ $win.WindowState = "Minimized" })
$UI["BtnMax"].Add_Click({ $win.WindowState = if ($win.WindowState -eq "Maximized") { "Normal" } else { "Maximized" } })
$UI["BtnClose"].Add_Click({ $win.Close() })

$UI["BtnLang"].Add_Click({
    $App.Lang = if ($App.Lang -eq "ar") { "en" } else { "ar" }
    Save-AppCfg
    Refresh-All
    $UI["TxtStatus"].Text = L "Ready"
})

$UI["NavPorts"].Add_Click({ Switch-View "ViewPorts" $UI["NavPorts"] })
$UI["NavFonts"].Add_Click({ Switch-View "ViewFonts" $UI["NavFonts"] })
$UI["NavSettings"].Add_Click({ Switch-View "ViewSettings" $UI["NavSettings"] })
$UI["NavUpdates"].Add_Click({ Switch-View "ViewUpdates" $UI["NavUpdates"] })

$UI["BtnBrowseGame"].Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $App.GameDir = $dlg.SelectedPath
        Save-AppCfg
        Refresh-All
    }
})

function Set-Mode($m) {
    $App.Mode = $m
    Save-AppCfg
    $pd = Get-ActivePortDir
    if ($pd) { [void](Sync-PortMod $pd $App.Mode $App.Font) }
    Refresh-All
}
$UI["BtnModeFull"].Add_Click({ Set-Mode "full" })
$UI["BtnModeSubs"].Add_Click({ Set-Mode "subs" })
$UI["BtnModeOff"].Add_Click({  Set-Mode "disabled" })

$UI["BtnAddCustomPort"].Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $leaf = (Split-Path $dlg.SelectedPath -Leaf) -replace '[^a-zA-Z0-9_-]','_'
        if (-not $leaf) { $leaf = "port" }
        $cid = "custom:$leaf"
        $App.Ports[$cid] = $dlg.SelectedPath
        $App.ActivePort = $cid
        Save-AppCfg
        [void](Sync-PortMod $dlg.SelectedPath $App.Mode $App.Font -FullCopy)
        Refresh-All
        $UI["TxtStatus"].Text = "$(L 'Activated') $leaf"
    }
})

$UI["BtnViewSlice"].Add_Click({ $App.FontFullCmp = $false; Update-FontPreviewImage })
$UI["BtnViewAll"].Add_Click({   $App.FontFullCmp = $true;  Update-FontPreviewImage })

$UI["BtnImportFont"].Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = "Fonts (*.ttf;*.otf;*.bin)|*.ttf;*.otf;*.bin"
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    $file = $dlg.FileName
    $ext  = [IO.Path]::GetExtension($file).ToLowerInvariant()
    $stem = ([IO.Path]::GetFileNameWithoutExtension($file) -replace '[^a-zA-Z0-9_]+','_').ToLowerInvariant() -replace '^ar_font_',''
    $fontsDir = Join-Path $LocalModsDir "arabic_data\fonts"
    $outBin   = Join-Path $fontsDir "ar_font_$stem.bin"

    if ($ext -eq ".bin") {
        Copy-Item $file $outBin -Force
    } else {
        $UI["BtnImportFont"].IsEnabled = $false
        [System.Windows.Forms.Application]::DoEvents()
        try {
            $builder = Join-Path $RootDir "tools\build_comfort_fonts.py"
            $baseLaf = Join-Path $fontsDir "ar_font_ibm_plex.bin"
            $p = Start-Process -FilePath "python" -ArgumentList "`"$builder`" --base-laf1 `"$baseLaf`" --regular `"$file`" --bold `"$file`" --out `"$outBin`"" -NoNewWindow -Wait -PassThru
            if ($p.ExitCode -ne 0) { throw "Font build failed ($($p.ExitCode))" }
        } finally {
            $UI["BtnImportFont"].IsEnabled = $true
        }
    }
    $App.Font = $stem
    Save-AppCfg
    $pd = Get-ActivePortDir
    if ($pd) { [void](Sync-PortMod $pd $App.Mode $stem -FullCopy) }
    Render-FontsList
    $UI["TxtStatus"].Text = "$(L 'FontApplied') $stem"
})

function Set-Category($catId, $btn) {
    $App.SetCat = $catId
    foreach ($b in @("CatAll","CatLaunch","CatDisplay","CatLight","CatShadow","CatWorld")) {
        $UI[$b].Tag = if ($UI[$b] -eq $btn) { "Selected" } else { "" }
    }
    Render-SettingsTable
}
$UI["CatAll"].Add_Click({     Set-Category "all" $UI["CatAll"] })
$UI["CatLaunch"].Add_Click({  Set-Category "launch" $UI["CatLaunch"] })
$UI["CatDisplay"].Add_Click({ Set-Category "display" $UI["CatDisplay"] })
$UI["CatLight"].Add_Click({   Set-Category "lighting" $UI["CatLight"] })
$UI["CatShadow"].Add_Click({  Set-Category "shadows_water" $UI["CatShadow"] })
$UI["CatWorld"].Add_Click({   Set-Category "world" $UI["CatWorld"] })
$UI["TxtSearchSet"].Add_TextChanged({
    $UI["TxtSearchHint"].Visibility = if ($UI["TxtSearchSet"].Text) { "Collapsed" } else { "Visible" }
    Render-SettingsTable
})

$UI["BtnResetSet"].Add_Click({
    $ini = Find-SettingsIni (Get-ActivePortDir)
    if ($ini -and (Test-Path $ini)) {
        Set-Content -LiteralPath $ini -Value "[picture]`r`n" -Encoding UTF8
    }
    $keysToRemove = @($App.Cfg.Keys | Where-Object { $_ -like "launch_*" })
    foreach ($k in $keysToRemove) { [void]$App.Cfg.Remove($k) }
    Save-AppCfg
    Render-SettingsTable
    $UI["TxtStatus"].Text = L "Ready"
})

$UI["BtnOpenIni"].Add_Click({
    $ini = Find-SettingsIni (Get-ActivePortDir)
    if ($ini -and (Test-Path $ini)) { Start-Process notepad.exe $ini }
})
$UI["BtnPlay"].Add_Click({
    $pd = Get-ActivePortDir
    if (-not $pd) { Switch-View "ViewPorts" $UI["NavPorts"]; return }
    [void](Sync-PortMod $pd $App.Mode $App.Font)
    $env:LARP_GAME_LANGUAGE = if ($App.Mode -eq "full") { "fr-FR" } else { "en-US" }
    $envMap = @{
        "launch_resolution"           = "LARP_RESOLUTION"
        "launch_kept_mips_mb"         = "LARP_KEPT_MIPS_MB"
        "launch_dstorage_cache_gb"    = "LARP_DSTORAGE_CACHE_GB"
        "launch_async_compute"        = "LARP_ASYNC_COMPUTE"
        "launch_vsync"                = "LARP_VSYNC"
        "launch_allow_tearing"        = "LARP_NO_TEARING"
        "launch_ultrawide"            = "LARP_ULTRAWIDE"
        "launch_dlss_preset"          = "LARP_DLSS_PRESET"
        "launch_rt"                   = "LARP_RT"
        "launch_lazy_pipelines"       = "LARP_LAZY_PIPELINES"
        "launch_perf_overlay"         = "LARP_PERF_OVERLAY"
        "launch_hide_pipeline_banner" = "LARP_HIDE_PIPELINE_BANNER"
    }
    foreach ($kv in $envMap.GetEnumerator()) {
        $v = $App.Cfg[$kv.Key]
        if ($v -and $v -notin @("default","auto")) {
            if ($kv.Key -eq "launch_allow_tearing") {
                [Environment]::SetEnvironmentVariable("LARP_NO_TEARING", $(if ($v -eq "true") { "0" } else { "1" }), "Process")
            } elseif ($v -in @("true","false")) {
                [Environment]::SetEnvironmentVariable($kv.Value, $(if ($v -eq "true") { "1" } else { "0" }), "Process")
            } else {
                [Environment]::SetEnvironmentVariable($kv.Value, $v, "Process")
            }
        }
    }
    $coreExe = @(
        (Join-Path $pd "target\release\vodka.exe"),
        (Join-Path $pd "target\release\larp.exe"),
        (Join-Path $pd "vodka.exe"),
        (Join-Path $pd "larp.exe")
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1

    $guiLauncher = @(
        (Join-Path $pd "vodka-launcher.exe"),
        (Join-Path $pd "larp-launcher.exe"),
        (Join-Path $pd "LarpCity.exe")
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1

    $gameExe = if ($App.GameDir) { Join-Path $App.GameDir "game_scarlett_master.exe" } else { "" }
    if ($coreExe -and $gameExe -and (Test-Path $gameExe)) {
        $console = if ($App.Cfg["launch_console"]) { $App.Cfg["launch_console"] } else { "series-x" }
        $cli = "run --execute --console $console"
        if ($App.Cfg["launch_card_budget"] -and $App.Cfg["launch_card_budget"] -ne "auto") { $cli += " --card-budget $($App.Cfg['launch_card_budget'])" }
        if ($App.Cfg["launch_stream_budget"] -and $App.Cfg["launch_stream_budget"] -ne "auto") { $cli += " --stream-budget $($App.Cfg['launch_stream_budget'])" }
        $cli += " `"$gameExe`""
        if ($App.Cfg["launch_skip_intro"] -ne "false") { $cli += " -- -skipintro" }
        Start-Process -FilePath $coreExe -ArgumentList $cli -WorkingDirectory (Split-Path $coreExe)
        $UI["TxtStatus"].Text = "$(L 'Play'): $(Get-PortDisplayName $App.ActivePort)"
    } elseif ($guiLauncher) {
        Start-Process -FilePath $guiLauncher -WorkingDirectory $pd
        $UI["TxtStatus"].Text = "$(L 'Play'): $(Split-Path $guiLauncher -Leaf)"
    } else {
        $UI["TxtStatus"].Text = L "NeedGame"
        Switch-View "ViewPorts" $UI["NavPorts"]
    }
})

$UI["BtnCheckUpd"].Add_Click({
    $UI["BtnCheckUpd"].IsEnabled = $false
    $UI["PrgUpd"].Visibility     = "Visible"
    $UI["TxtUpdStatus"].Text     = L "UpdChecking"

    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $ps = [powershell]::Create().AddScript({
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/Tetn5/GTA6-Arabic/releases/latest" -Headers @{ "User-Agent" = "GTA6-Arabic-Launcher" }
        $asset = $rel.assets | Where-Object { $_.name -like "*.zip" } | Select-Object -First 1
        return @{ Tag = [string]$rel.tag_name; Url = if ($asset) { [string]$asset.browser_download_url } else { "" } }
    })
    $ps.Runspace = $rs
    $handle = $ps.BeginInvoke()

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Tag = @{ Ps = $ps; Rs = $rs; Handle = $handle }
    $timer.Add_Tick({
        $ctx = $this.Tag
        if ($ctx.Handle.IsCompleted) {
            $this.Stop()
            $UI["PrgUpd"].Visibility = "Collapsed"
            $UI["BtnCheckUpd"].IsEnabled = $true
            try {
                $out = $ctx.Ps.EndInvoke($ctx.Handle)
                $res = $out[0]
                $rTag = [string]$res.Tag
                if ($rTag -and (Is-NewerVer $App.Ver $rTag) -and $res.Url) {
                    $App.LatestTag = $rTag
                    $UI["TxtUpdStatus"].Text = "$(L 'UpdAvail') $rTag"
                    $UI["BtnInstallUpd"].IsEnabled = $true
                } else {
                    $UI["TxtUpdStatus"].Text = "$(L 'UpdLatest') ($($App.Ver))"
                    $UI["BtnInstallUpd"].IsEnabled = $false
                }
            } catch {
                $UI["TxtUpdStatus"].Text = "Error: $($_.Exception.Message)"
            } finally {
                $ctx.Ps.Dispose(); $ctx.Rs.Close(); $ctx.Rs.Dispose()
            }
        }
    })
    $timer.Start()
})

$UI["BtnInstallUpd"].Add_Click({
    $UI["BtnInstallUpd"].IsEnabled = $false
    $UI["BtnCheckUpd"].IsEnabled   = $false
    $UI["PrgUpd"].Visibility       = "Visible"
    $UI["TxtUpdStatus"].Text       = L "UpdRunning"

    $helper = Join-Path $RootDir "tools\launcher_helper.ps1"
    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $ps = [powershell]::Create().AddScript({
        param($h, $r)
        & powershell -NoProfile -ExecutionPolicy Bypass -File $h -Action update -RootDir $r -Arg1 apply
    }).AddArgument($helper).AddArgument($RootDir)
    $ps.Runspace = $rs
    $handle = $ps.BeginInvoke()

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(150)
    $timer.Tag = @{ Ps = $ps; Rs = $rs; Handle = $handle }
    $timer.Add_Tick({
        $ctx = $this.Tag
        if ($ctx.Handle.IsCompleted) {
            $this.Stop()
            $UI["PrgUpd"].Visibility = "Collapsed"
            $UI["BtnCheckUpd"].IsEnabled = $true
            try {
                [void]$ctx.Ps.EndInvoke($ctx.Handle)
                if ($App.LatestTag) { $App.Ver = $App.LatestTag }
                $pd = Get-ActivePortDir
                if ($pd) { [void](Sync-PortMod $pd $App.Mode $App.Font -FullCopy) }
                $UI["TxtUpdStatus"].Text = "$(L 'UpdSuccess') $($App.Ver)"
                Refresh-All
            } catch {
                $UI["TxtUpdStatus"].Text = "Error: $($_.Exception.Message)"
            } finally {
                $ctx.Ps.Dispose(); $ctx.Rs.Close(); $ctx.Rs.Dispose()
            }
        }
    })
    $timer.Start()
})
$initPd = Get-ActivePortDir
if ($initPd) { [void](Sync-PortMod $initPd $App.Mode $App.Font) }
Refresh-All
$UI["TxtStatus"].Text = L "Ready"
[void]$win.ShowDialog()
