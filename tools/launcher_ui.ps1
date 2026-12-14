param(
    [Parameter(Mandatory=$true)][string]$RootDir
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

# ---------------------------------------------------------------------------
# Paths & In-Process Fast Core Engine (Zero subprocess lag)
# ---------------------------------------------------------------------------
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
    if ($cfg["vodka_dir"] -and (Test-Path $cfg["vodka_dir"])) { return $cfg["vodka_dir"] }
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

function Get-VodkaModsDir($vodkaDir) {
    if (-not $vodkaDir) { return "" }
    $m = if (Test-Path (Join-Path $vodkaDir "target\release\vodka.exe")) {
        Join-Path $vodkaDir "target\release\mods"
    } else {
        Join-Path $vodkaDir "mods"
    }
    if (-not (Test-Path $m)) { New-Item -ItemType Directory -Force -Path $m | Out-Null }
    return $m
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

function Sync-ModQuick($vodkaDir, $mode, $font, [switch]$FullCopy) {
    if (-not $vodkaDir -or -not (Test-Path $vodkaDir)) { return $false }
    $dstMods = Get-VodkaModsDir $vodkaDir
    $dstData = Join-Path $dstMods "arabic_data"
    $srcData = Join-Path $LocalModsDir "arabic_data"
    New-Item -ItemType Directory -Force -Path (Join-Path $dstData "fonts") | Out-Null

    $dstPack = Join-Path $dstData "ar_strings_packed.bin"
    $srcPack = Join-Path $srcData "ar_strings_packed.bin"
    if ($FullCopy -or -not (Test-Path $dstPack) -or ((Get-Item $srcPack).Length -ne (Get-Item $dstPack).Length)) {
        Copy-Item $srcPack $dstPack -Force
    }

    $srcSubs = Join-Path $srcData "ar_subtitles_only.bin"
    $dstSubs = Join-Path $dstData "ar_subtitles_only.bin"
    if ((Test-Path $srcSubs) -and ($FullCopy -or -not (Test-Path $dstSubs) -or ((Get-Item $srcSubs).Length -ne (Get-Item $dstSubs).Length))) {
        Copy-Item $srcSubs $dstSubs -Force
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

    $srcDll  = Join-Path $LocalModsDir "gta6_arabic_fr.dll"
    $frDll   = Join-Path $dstMods "gta6_arabic_fr.dll"
    $subsDll = Join-Path $dstMods "gta6_arabic_subs.dll"
    $disDll  = Join-Path $dstMods "gta6_arabic_fr.dll.disabled"

    foreach ($f in @($frDll, $subsDll, $disDll)) {
        if (Test-Path $f) { Remove-Item $f -Force }
    }

    if ($mode -eq "subs") {
        Copy-Item $srcDll $subsDll -Force
        Set-VodkaLanguage "en-US"
    } elseif ($mode -eq "disabled") {
        Copy-Item $srcDll $disDll -Force
        Set-VodkaLanguage "en-US"
    } else {
        Copy-Item $srcDll $frDll -Force
        Set-VodkaLanguage "fr-FR"
    }
    return $true
}

function Find-SettingsIni($vodkaDir) {
    $candidates = @(
        "P:\larp-data\7952987A\settings.ini",
        (Join-Path $env:LOCALAPPDATA "VIctory\settings.ini"),
        (Join-Path $env:APPDATA "app.skuza.vodka\settings.ini")
    )
    if ($vodkaDir) {
        $candidates += @(
            (Join-Path $vodkaDir "settings.ini"),
            (Join-Path $vodkaDir "target\release\settings.ini")
        )
    }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return ""
}

# ---------------------------------------------------------------------------
# Localization Dictionary (Arabic & English)
# ---------------------------------------------------------------------------
$I18N = @{
    ar = @{
        AppTitle      = "مشغل تعريب GTA VI"
        LangToggle    = "English"
        NavSetup      = "الإعداد والتشغيل"
        NavFonts      = "الخطوط العربية"
        NavGraphics   = "إعدادات البورت"
        NavUpdates    = "التحديثات"
        PlayBtn       = "تشغيل اللعبة"
        SyncBtn       = "مزامنة الملفات"
        SecVodka      = "مسار بورت VODKA"
        BtnBrowse     = "تغيير المسار"
        BtnOpenMods   = "فتح مجلد المود"
        NotSet        = "لم يتم تحديد المجلد بعد — اضغط تغيير المسار"
        SecMode       = "وضع التعريب (اضغط للتفعيل الفوري)"
        ModeFullTitle = "التعريب الكامل"
        ModeFullDesc  = "تعريب القوائم، الجوال، الخريطة، التلميحات، والحوارات (يستبدل خانة الفرنسية fr-FR ويترك الإنجليزية سليمة)."
        ModeSubsTitle = "ترجمة الحوارات فقط"
        ModeSubsDesc  = "إبقاء القوائم والجوال والخريطة بالإنجليزية (en-US) مع عرض ترجمة القصة والحوارات بالعربية."
        ModeOffTitle  = "إيقاف المود مؤقتاً"
        ModeOffDesc   = "تعطيل ملف التعريب مؤقتاً لتشغيل اللعبة بلغتها الأصلية دون حذف أي ملفات."
        SecQuickInfo  = "حالة التثبيت"
        LblFontNow    = "الخط النشط:"
        LblModStatus  = "حالة المود:"
        StatusSynced  = "مثبت وجاهز داخل مجلد المودات"
        StatusNoVodka = "بانتظار تحديد مجلد VODKA"
        FontsHeader   = "الخطوط العربية"
        FontsSub      = "اختر أي خط من القائمة لتفعيله فوراً، أو أضف ملف خط خارجي بصيغة TTF أو OTF أو BIN."
        BtnAddFont    = "إضافة خط خارجي..."
        BtnOpenPrev   = "فتح صورة المقارنة الكاملة"
        PreviewLabel  = "معاينة الخطوط داخل اللعبة"
        SampleLabel   = "نموذج العرض:"
        SampleText    = "كنت أعمل مع كال من أجل دوني. توجه إلى نقطة الاعتراض."
        GfxHeader     = "إعدادات بورت VODKA والرسوميات"
        GfxSub        = "تعديل ملف settings.ini الخاص بالبورت مباشرة."
        LblDisplay    = "وضع العرض"
        LblFps        = "سقف الإطارات"
        LblUpscaler   = "تقنية الترقية"
        LblUpMode     = "جودة الترقية"
        LblFg         = "توليد الإطارات"
        LblBlur       = "ضبابية الحركة"
        LblCrowd      = "كثافة المشاة"
        LblTraffic    = "كثافة المرور"
        BtnSaveGfx    = "حفظ الإعدادات"
        BtnOpenIni    = "فتح settings.ini"
        UpdHeader     = "تحديث التعريب"
        UpdSub        = "فحص وتنزيل أحدث نسخة من مستودع Tetn5/GTA6-Arabic على GitHub مع الحفاظ على خطوطك المضافة."
        LblCurVer     = "الإصدار الحالي"
        BtnCheckUpd   = "فحص التحديثات"
        BtnApplyUpd   = "تنزيل وتثبيت التحديث"
        UpdIdle       = "اضغط 'فحص التحديثات' للتحقق من وجود إصدار أحدث."
        UpdChecking   = "جاري الاتصال بـ GitHub..."
        UpdLatest     = "لديك أحدث إصدار بالفعل"
        UpdFound      = "يتوفر تحديث جديد:"
        UpdInstalling = "جاري تنزيل الحزمة وتحديث الملفات..."
        UpdDone       = "تم التحديث بنجاح إلى"
        MsgReady      = "جاهز"
        MsgModeSet    = "تم تفعيل الوضع:"
        MsgFontSet    = "تم تفعيل الخط:"
        MsgSynced     = "تمت مزامنة ملفات التعريب مع VODKA بنجاح"
        MsgGfxSaved   = "تم حفظ إعدادات الرسوميات في settings.ini"
        MsgNoIni      = "ملف settings.ini غير موجود بعد (شغّل اللعبة مرة واحدة أولاً)"
        MsgLaunched   = "تم تشغيل VODKA"
        MsgFontBuild  = "جاري بناء حزمة الخط العربي من ملف TTF..."
        MsgFontAdded  = "تمت إضافة وتفعيل الخط:"
    }
    en = @{
        AppTitle      = "GTA VI Arabic Launcher"
        LangToggle    = "العربية"
        NavSetup      = "Setup & Launch"
        NavFonts      = "Arabic Fonts"
        NavGraphics   = "Port Graphics"
        NavUpdates    = "Updates"
        PlayBtn       = "Launch GTA VI"
        SyncBtn       = "Re-sync Files"
        SecVodka      = "VODKA Port Directory"
        BtnBrowse     = "Change Folder"
        BtnOpenMods   = "Open Mods Folder"
        NotSet        = "VODKA directory not set — click Change Folder"
        SecMode       = "Localization Mode (Click to activate instantly)"
        ModeFullTitle = "Full Arabic"
        ModeFullDesc  = "Translates menus, HUD, phone, map, tips, and subtitles via the French slot (fr-FR). English stays untouched."
        ModeSubsTitle = "Subtitles Only"
        ModeSubsDesc  = "Keeps menus, phone, and HUD in English (en-US) while displaying RTL Arabic subtitles for dialogue."
        ModeOffTitle  = "Disable Mod"
        ModeOffDesc  = "Temporarily disables the Arabic DLL without removing installed packs or custom fonts."
        SecQuickInfo  = "Installation Status"
        LblFontNow    = "Active Font:"
        LblModStatus  = "Mod Status:"
        StatusSynced  = "Installed & synced in mods folder"
        StatusNoVodka = "Waiting for VODKA folder selection"
        FontsHeader   = "Arabic Fonts"
        FontsSub      = "Click any font below to activate it immediately, or import a custom font (.ttf / .otf / .bin)."
        BtnAddFont    = "Import Font..."
        BtnOpenPrev   = "Open Full Comparison Image"
        PreviewLabel  = "In-Game Font Comparison"
        SampleLabel   = "Sample Preview:"
        SampleText    = "كنت أعمل مع كال من أجل دوني. توجه إلى نقطة الاعتراض."
        GfxHeader     = "VODKA Port & Graphics"
        GfxSub        = "Directly configure VODKA's settings.ini parameters."
        LblDisplay    = "Display Mode"
        LblFps        = "Frame Rate Cap"
        LblUpscaler   = "Upscaler"
        LblUpMode     = "Upscaler Quality"
        LblFg         = "Frame Generation"
        LblBlur       = "Motion Blur"
        LblCrowd      = "Crowd Density"
        LblTraffic    = "Traffic Density"
        BtnSaveGfx    = "Save Settings"
        BtnOpenIni    = "Open settings.ini"
        UpdHeader     = "Localization Updates"
        UpdSub        = "Check Tetn5/GTA6-Arabic on GitHub for new releases while keeping your custom fonts intact."
        LblCurVer     = "Installed Version"
        BtnCheckUpd   = "Check for Updates"
        BtnApplyUpd   = "Download & Install"
        UpdIdle       = "Click 'Check for Updates' to query GitHub Releases."
        UpdChecking   = "Querying GitHub Releases..."
        UpdLatest     = "You are running the latest release"
        UpdFound      = "New release available:"
        UpdInstalling = "Downloading release archive and updating files..."
        UpdDone       = "Successfully updated to"
        MsgReady      = "Ready"
        MsgModeSet    = "Activated mode:"
        MsgFontSet    = "Activated font:"
        MsgSynced     = "Mod files synced to VODKA"
        MsgGfxSaved   = "Graphics settings written to settings.ini"
        MsgNoIni      = "settings.ini not found yet (run the game once first)"
        MsgLaunched   = "Launched VODKA"
        MsgFontBuild  = "Compiling Scaleform LAF1 font pack from TTF..."
        MsgFontAdded  = "Imported & activated font:"
    }
}

# ---------------------------------------------------------------------------
# Frameless Dark Desktop XAML (Zero Clipping, Custom Dark Controls, RTL/LTR)
# ---------------------------------------------------------------------------
[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="GTA VI Arabic Launcher"
        Width="960" Height="640"
        MinWidth="860" MinHeight="560"
        WindowStartupLocation="CenterScreen"
        WindowStyle="None"
        ResizeMode="CanResize"
        Background="#0B0E14"
        Foreground="#E5E9F0"
        FontFamily="Segoe UI"
        UseLayoutRounding="True"
        SnapsToDevicePixels="True">

    <shell:WindowChrome.WindowChrome>
        <shell:WindowChrome CaptionHeight="0" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0"/>
    </shell:WindowChrome.WindowChrome>

    <Window.Resources>
        <!-- Solid Brushes for Dark ComboBox Popup -->
        <SolidColorBrush x:Key="{x:Static SystemColors.WindowBrushKey}" Color="#161B26"/>
        <SolidColorBrush x:Key="{x:Static SystemColors.ControlTextBrushKey}" Color="#E5E9F0"/>
        <SolidColorBrush x:Key="{x:Static SystemColors.HighlightBrushKey}" Color="#1D4ED8"/>
        <SolidColorBrush x:Key="{x:Static SystemColors.HighlightTextBrushKey}" Color="#FFFFFF"/>

        <!-- Caption Button -->
        <Style x:Key="CapBtn" TargetType="Button">
            <Setter Property="Width" Value="42"/>
            <Setter Property="Height" Value="36"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#94A3B8"/>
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
                                <Setter TargetName="bd" Property="Background" Value="#1E2636"/>
                                <Setter Property="Foreground" Value="#F8FAFC"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="CloseCapBtn" TargetType="Button" BasedOn="{StaticResource CapBtn}">
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#DC2626"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Sidebar Navigation Item -->
        <Style x:Key="NavItem" TargetType="Button">
            <Setter Property="Height" Value="40"/>
            <Setter Property="Margin" Value="10,2"/>
            <Setter Property="Padding" Value="14,0"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#94A3B8"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="FontSize" Value="13.5"/>
            <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6" BorderThickness="1" BorderBrush="Transparent">
                            <Grid>
                                <Border x:Name="bar" Width="3" HorizontalAlignment="Left" Margin="0,8" CornerRadius="2" Background="Transparent"/>
                                <ContentPresenter VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                            </Grid>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#161C28"/>
                                <Setter Property="Foreground" Value="#E2E8F0"/>
                            </Trigger>
                            <Trigger Property="Tag" Value="Active">
                                <Setter TargetName="bd" Property="Background" Value="#182030"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#253147"/>
                                <Setter TargetName="bar" Property="Background" Value="#38BDF8"/>
                                <Setter Property="Foreground" Value="#F8FAFC"/>
                                <Setter Property="FontWeight" Value="SemiBold"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Action Buttons -->
        <Style x:Key="AccentBtn" TargetType="Button">
            <Setter Property="Background" Value="#0284C7"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="Height" Value="38"/>
            <Setter Property="Padding" Value="18,0"/>
            <Setter Property="FontSize" Value="13.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="6">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#0EA5E9"/>
                            </Trigger>
                            <Trigger Property="IsPressed" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#0369A1"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#1E293B"/>
                                <Setter Property="Foreground" Value="#64748B"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SubtleBtn" TargetType="Button">
            <Setter Property="Background" Value="#182030"/>
            <Setter Property="Foreground" Value="#DCE3EE"/>
            <Setter Property="BorderBrush" Value="#28344B"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Height" Value="34"/>
            <Setter Property="Padding" Value="14,0"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="6">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#212B3F"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#3B4C6B"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Interactive Mode Selection Card -->
        <Style x:Key="ModeCardBtn" TargetType="Button">
            <Setter Property="Background" Value="#121722"/>
            <Setter Property="BorderBrush" Value="#212A3B"/>
            <Setter Property="BorderThickness" Value="1.5"/>
            <Setter Property="Padding" Value="16,13"/>
            <Setter Property="Margin" Value="0,0,0,9"/>
            <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="8" Padding="{TemplateBinding Padding}">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#161D2B"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#334155"/>
                            </Trigger>
                            <Trigger Property="Tag" Value="Selected">
                                <Setter TargetName="bd" Property="Background" Value="#132033"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#0EA5E9"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <!-- Dark ComboBox Template -->
        <ControlTemplate x:Key="DarkComboToggle" TargetType="ToggleButton">
            <Border x:Name="bd" Background="#161C28" BorderBrush="#28344B" BorderThickness="1" CornerRadius="6">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="28"/>
                    </Grid.ColumnDefinitions>
                    <Path Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Center" Data="M 0 0 L 4 4 L 8 0 Z" Fill="#94A3B8"/>
                </Grid>
            </Border>
            <ControlTemplate.Triggers>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter TargetName="bd" Property="BorderBrush" Value="#3B4C6B"/>
                </Trigger>
            </ControlTemplate.Triggers>
        </ControlTemplate>

        <Style TargetType="ComboBox">
            <Setter Property="Height" Value="34"/>
            <Setter Property="Foreground" Value="#E5E9F0"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBox">
                        <Grid>
                            <ToggleButton Template="{StaticResource DarkComboToggle}" Focusable="False"
                                          IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}"
                                          ClickMode="Press"/>
                            <ContentPresenter IsHitTestVisible="False" Content="{TemplateBinding SelectionBoxItem}"
                                              Margin="11,0,30,0" VerticalAlignment="Center" HorizontalAlignment="Left"/>
                            <Popup IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom" Focusable="False" AllowsTransparency="True">
                                <Border Background="#161C28" BorderBrush="#334155" BorderThickness="1" CornerRadius="6" Margin="0,2,0,0"
                                        MinWidth="{TemplateBinding ActualWidth}" MaxHeight="220">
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
            <Setter Property="Padding" Value="10,7"/>
            <Setter Property="Foreground" Value="#E2E8F0"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBoxItem">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsHighlighted" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#0284C7"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ListBoxItem">
            <Setter Property="Padding" Value="12,9"/>
            <Setter Property="Margin" Value="0,0,0,4"/>
            <Setter Property="Foreground" Value="#CBD5E1"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ListBoxItem">
                        <Border x:Name="bd" Background="#131823" BorderBrush="#212A3B" BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#192131"/>
                            </Trigger>
                            <Trigger Property="IsSelected" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#132338"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#0EA5E9"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                                <Setter Property="FontWeight" Value="SemiBold"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border BorderBrush="#222B3C" BorderThickness="1">
        <Grid>
            <Grid.RowDefinitions>
                <RowDefinition Height="38"/>
                <RowDefinition Height="*"/>
                <RowDefinition Height="32"/>
            </Grid.RowDefinitions>

            <!-- Custom Frameless Titlebar (Always LTR for standard Windows caption placement) -->
            <Border x:Name="TitleBar" Grid.Row="0" Background="#0E121A" BorderBrush="#1C2331" BorderThickness="0,0,0,1" FlowDirection="LeftToRight">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center" Margin="14,0">
                        <Border Width="8" Height="8" CornerRadius="4" Background="#0EA5E9" VerticalAlignment="Center" Margin="0,0,9,0"/>
                        <TextBlock x:Name="TxtWinTitle" Text="GTA VI Arabic Launcher" FontSize="12.5" FontWeight="SemiBold" Foreground="#CBD5E1" VerticalAlignment="Center"/>
                        <Border Background="#172030" BorderBrush="#26344D" BorderThickness="1" CornerRadius="4" Padding="6,1" Margin="10,0,0,0" VerticalAlignment="Center">
                            <TextBlock x:Name="TxtVerBadge" Text="v0.8" FontSize="11" Foreground="#38BDF8"/>
                        </Border>
                    </StackPanel>

                    <Button x:Name="BtnLangToggle" Grid.Column="1" Content="العربية" Style="{StaticResource SubtleBtn}" Height="25" Padding="10,0" FontSize="11.5" Margin="0,0,8,0" VerticalAlignment="Center"/>

                    <StackPanel Grid.Column="2" Orientation="Horizontal">
                        <Button x:Name="BtnMin" Content="—" Style="{StaticResource CapBtn}"/>
                        <Button x:Name="BtnMax" Content="□" Style="{StaticResource CapBtn}"/>
                        <Button x:Name="BtnClose" Content="✕" Style="{StaticResource CloseCapBtn}"/>
                    </StackPanel>
                </Grid>
            </Border>

            <!-- Body -->
            <Grid x:Name="MainGrid" Grid.Row="1">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="215"/>
                    <ColumnDefinition Width="*"/>
                </Grid.ColumnDefinitions>

                <!-- Sidebar -->
                <Border Grid.Column="0" Background="#0E121A" BorderBrush="#1C2331" BorderThickness="0,0,1,0">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="Auto"/>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <StackPanel Grid.Row="0" Margin="18,16,18,12">
                            <TextBlock Text="GTA VI ARABIC" FontSize="15" FontWeight="Bold" Foreground="#F1F5F9"/>
                            <TextBlock Text="Tetn_5  •  github.com/Tetn5" FontSize="11.5" Foreground="#64748B" Margin="0,2,0,0" FlowDirection="LeftToRight"/>
                        </StackPanel>

                        <StackPanel Grid.Row="1" Margin="0,4,0,0">
                            <Button x:Name="NavSetup" Content="Setup &amp; Launch" Style="{StaticResource NavItem}" Tag="Active"/>
                            <Button x:Name="NavFonts" Content="Arabic Fonts" Style="{StaticResource NavItem}"/>
                            <Button x:Name="NavGraphics" Content="Port Graphics" Style="{StaticResource NavItem}"/>
                            <Button x:Name="NavUpdates" Content="Updates" Style="{StaticResource NavItem}"/>
                        </StackPanel>

                        <StackPanel Grid.Row="2" Margin="12,12">
                            <Button x:Name="BtnSyncSide" Content="Re-sync Files" Style="{StaticResource SubtleBtn}" Margin="0,0,0,8"/>
                            <Button x:Name="BtnPlaySide" Content="Launch GTA VI" Style="{StaticResource AccentBtn}" Height="42"/>
                        </StackPanel>
                    </Grid>
                </Border>

                <!-- Pages Host (ScrollViewer prevents any clipping at small window sizes) -->
                <ScrollViewer Grid.Column="1" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="24,20,24,18">
                    <Grid>
                        <!-- PAGE 1: SETUP & LAUNCH -->
                        <StackPanel x:Name="PageSetup" Visibility="Visible">
                            <!-- VODKA Path Section -->
                            <TextBlock x:Name="LblSecVodka" Text="VODKA Port Directory" FontSize="12.5" FontWeight="SemiBold" Foreground="#94A3B8" Margin="0,0,0,6"/>
                            <Border Background="#121722" BorderBrush="#212A3B" BorderThickness="1" CornerRadius="8" Padding="14,12" Margin="0,0,0,18">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="Auto"/>
                                        <ColumnDefinition Width="Auto"/>
                                    </Grid.ColumnDefinitions>
                                    <TextBlock x:Name="TxtVodkaPath" Grid.Column="0" Text="P:\..." FontSize="13" Foreground="#E2E8F0" VerticalAlignment="Center"
                                               TextTrimming="CharacterEllipsis" FlowDirection="LeftToRight" Margin="0,0,12,0"/>
                                    <Button x:Name="BtnOpenMods" Grid.Column="1" Content="Open Mods Folder" Style="{StaticResource SubtleBtn}" Margin="6,0"/>
                                    <Button x:Name="BtnBrowseVodka" Grid.Column="2" Content="Change Folder" Style="{StaticResource SubtleBtn}"/>
                                </Grid>
                            </Border>

                            <!-- Interactive Mode Selector -->
                            <TextBlock x:Name="LblSecMode" Text="Localization Mode (Click to activate instantly)" FontSize="12.5" FontWeight="SemiBold" Foreground="#94A3B8" Margin="0,0,0,8"/>

                            <Button x:Name="CardModeFull" Style="{StaticResource ModeCardBtn}" Tag="Selected">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="18"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <Ellipse x:Name="DotFull" Grid.Column="0" Width="10" Height="10" Fill="#38BDF8" VerticalAlignment="Top" Margin="0,5,0,0"/>
                                    <StackPanel Grid.Column="1" Margin="8,0,0,0">
                                        <TextBlock x:Name="TxtModeFullTitle" Text="Full Arabic" FontSize="14" FontWeight="SemiBold" Foreground="#F8FAFC"/>
                                        <TextBlock x:Name="TxtModeFullDesc" Text="..." FontSize="12" Foreground="#94A3B8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                                    </StackPanel>
                                </Grid>
                            </Button>

                            <Button x:Name="CardModeSubs" Style="{StaticResource ModeCardBtn}">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="18"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <Ellipse x:Name="DotSubs" Grid.Column="0" Width="10" Height="10" Stroke="#475569" StrokeThickness="1.5" Fill="Transparent" VerticalAlignment="Top" Margin="0,5,0,0"/>
                                    <StackPanel Grid.Column="1" Margin="8,0,0,0">
                                        <TextBlock x:Name="TxtModeSubsTitle" Text="Subtitles Only" FontSize="14" FontWeight="SemiBold" Foreground="#F8FAFC"/>
                                        <TextBlock x:Name="TxtModeSubsDesc" Text="..." FontSize="12" Foreground="#94A3B8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                                    </StackPanel>
                                </Grid>
                            </Button>

                            <Button x:Name="CardModeOff" Style="{StaticResource ModeCardBtn}">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="18"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <Ellipse x:Name="DotOff" Grid.Column="0" Width="10" Height="10" Stroke="#475569" StrokeThickness="1.5" Fill="Transparent" VerticalAlignment="Top" Margin="0,5,0,0"/>
                                    <StackPanel Grid.Column="1" Margin="8,0,0,0">
                                        <TextBlock x:Name="TxtModeOffTitle" Text="Disable Mod" FontSize="14" FontWeight="SemiBold" Foreground="#F8FAFC"/>
                                        <TextBlock x:Name="TxtModeOffDesc" Text="..." FontSize="12" Foreground="#94A3B8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                                    </StackPanel>
                                </Grid>
                            </Button>

                            <!-- Compact Status Strip -->
                            <Border Background="#121722" BorderBrush="#212A3B" BorderThickness="1" CornerRadius="8" Padding="14,11" Margin="0,8,0,0">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="Auto"/>
                                    </Grid.ColumnDefinitions>
                                    <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center">
                                        <TextBlock x:Name="LblModStatus" Text="Mod Status:" FontSize="12.5" Foreground="#94A3B8" Margin="0,0,6,0"/>
                                        <TextBlock x:Name="TxtModStatusVal" Text="Installed" FontSize="12.5" FontWeight="SemiBold" Foreground="#38BDF8"/>
                                    </StackPanel>
                                    <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                                        <TextBlock x:Name="LblFontNow" Text="Active Font:" FontSize="12.5" Foreground="#94A3B8" Margin="0,0,6,0"/>
                                        <TextBlock x:Name="TxtFontNowVal" Text="ibm_plex" FontSize="12.5" FontWeight="SemiBold" Foreground="#F8FAFC" FlowDirection="LeftToRight"/>
                                    </StackPanel>
                                </Grid>
                            </Border>
                        </StackPanel>

                        <!-- PAGE 2: FONTS -->
                        <Grid x:Name="PageFonts" Visibility="Collapsed">
                            <Grid.RowDefinitions>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="Auto"/>
                                <RowDefinition Height="Auto"/>
                            </Grid.RowDefinitions>

                            <StackPanel Grid.Row="0" Margin="0,0,0,14">
                                <TextBlock x:Name="TxtFontsHeader" Text="Arabic Fonts" FontSize="18" FontWeight="SemiBold"/>
                                <TextBlock x:Name="TxtFontsSub" Text="..." FontSize="12.5" Foreground="#94A3B8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                            </StackPanel>

                            <Grid Grid.Row="1">
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="240"/>
                                    <ColumnDefinition Width="16"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>

                                <StackPanel Grid.Column="0">
                                    <ListBox x:Name="LstFonts" Background="Transparent" BorderThickness="0" MaxHeight="310" FlowDirection="LeftToRight"/>
                                    <Button x:Name="BtnAddFont" Content="Import Font..." Style="{StaticResource AccentBtn}" Margin="0,8,0,0"/>
                                </StackPanel>

                                <Border Grid.Column="2" Background="#121722" BorderBrush="#212A3B" BorderThickness="1" CornerRadius="8" Padding="14">
                                    <StackPanel>
                                        <Grid Margin="0,0,0,8">
                                            <Grid.ColumnDefinitions>
                                                <ColumnDefinition Width="*"/>
                                                <ColumnDefinition Width="Auto"/>
                                            </Grid.ColumnDefinitions>
                                            <TextBlock x:Name="TxtPreviewLabel" Grid.Column="0" Text="In-Game Font Comparison" FontSize="12.5" FontWeight="SemiBold" Foreground="#94A3B8" VerticalAlignment="Center"/>
                                            <Button x:Name="BtnOpenPrev" Grid.Column="1" Content="Open Image" Style="{StaticResource SubtleBtn}" Height="28" Padding="10,0" FontSize="11.5"/>
                                        </Grid>

                                        <Border Background="#0B0E14" BorderBrush="#1E2636" BorderThickness="1" CornerRadius="6" Height="220" ClipToBounds="True">
                                            <Image x:Name="ImgFontPreview" Stretch="Uniform"/>
                                        </Border>

                                        <Border Background="#0E131D" BorderBrush="#1E2636" BorderThickness="1" CornerRadius="6" Padding="12,10" Margin="0,10,0,0">
                                            <StackPanel>
                                                <TextBlock x:Name="TxtSampleLabel" Text="Sample Preview:" FontSize="11.5" Foreground="#64748B"/>
                                                <TextBlock x:Name="TxtSampleText" Text="كنت أعمل مع كال من أجل دوني. توجه إلى نقطة الاعتراض." FontSize="15" Foreground="#F1F5F9" Margin="0,4,0,0" TextWrapping="Wrap" FlowDirection="RightToLeft"/>
                                            </StackPanel>
                                        </Border>
                                    </StackPanel>
                                </Border>
                            </Grid>
                        </Grid>

                        <!-- PAGE 3: GRAPHICS -->
                        <StackPanel x:Name="PageGraphics" Visibility="Collapsed">
                            <TextBlock x:Name="TxtGfxHeader" Text="VODKA Port &amp; Graphics" FontSize="18" FontWeight="SemiBold"/>
                            <TextBlock x:Name="TxtGfxSub" Text="..." FontSize="12.5" Foreground="#94A3B8" Margin="0,3,0,14"/>

                            <Border Background="#121722" BorderBrush="#212A3B" BorderThickness="1" CornerRadius="8" Padding="16" Margin="0,0,0,14">
                                <Grid>
                                    <Grid.ColumnDefinitions>
                                        <ColumnDefinition Width="*"/>
                                        <ColumnDefinition Width="18"/>
                                        <ColumnDefinition Width="*"/>
                                    </Grid.ColumnDefinitions>
                                    <Grid.RowDefinitions>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="Auto"/>
                                        <RowDefinition Height="Auto"/>
                                    </Grid.RowDefinitions>

                                    <StackPanel Grid.Row="0" Grid.Column="0" Margin="0,0,0,12">
                                        <TextBlock x:Name="LblDisplay" Text="Display Mode" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbDisplay" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="borderless"/>
                                            <ComboBoxItem Content="fullscreen"/>
                                            <ComboBoxItem Content="windowed"/>
                                        </ComboBox>
                                    </StackPanel>

                                    <StackPanel Grid.Row="0" Grid.Column="2" Margin="0,0,0,12">
                                        <TextBlock x:Name="LblFps" Text="Frame Rate Cap" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbFps" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="30"/>
                                            <ComboBoxItem Content="60"/>
                                            <ComboBoxItem Content="120"/>
                                            <ComboBoxItem Content="unlimited"/>
                                        </ComboBox>
                                    </StackPanel>

                                    <StackPanel Grid.Row="1" Grid.Column="0" Margin="0,0,0,12">
                                        <TextBlock x:Name="LblUpscaler" Text="Upscaler" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbUpscaler" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="dlss"/>
                                            <ComboBoxItem Content="fsr"/>
                                            <ComboBoxItem Content="xess"/>
                                            <ComboBoxItem Content="off"/>
                                        </ComboBox>
                                    </StackPanel>

                                    <StackPanel Grid.Row="1" Grid.Column="2" Margin="0,0,0,12">
                                        <TextBlock x:Name="LblUpMode" Text="Upscaler Quality" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbUpscalerMode" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="quality"/>
                                            <ComboBoxItem Content="balanced"/>
                                            <ComboBoxItem Content="performance"/>
                                            <ComboBoxItem Content="dlaa"/>
                                        </ComboBox>
                                    </StackPanel>

                                    <StackPanel Grid.Row="2" Grid.Column="0" Margin="0,0,0,12">
                                        <TextBlock x:Name="LblFg" Text="Frame Generation" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbFg" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="off"/>
                                            <ComboBoxItem Content="2x"/>
                                            <ComboBoxItem Content="3x"/>
                                            <ComboBoxItem Content="4x"/>
                                        </ComboBox>
                                    </StackPanel>

                                    <StackPanel Grid.Row="2" Grid.Column="2" Margin="0,0,0,12">
                                        <TextBlock x:Name="LblBlur" Text="Motion Blur" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbBlur" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="off"/>
                                            <ComboBoxItem Content="on"/>
                                        </ComboBox>
                                    </StackPanel>

                                    <StackPanel Grid.Row="3" Grid.Column="0">
                                        <TextBlock x:Name="LblCrowd" Text="Crowd Density" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbCrowd" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="50%"/>
                                            <ComboBoxItem Content="75%"/>
                                            <ComboBoxItem Content="85%"/>
                                            <ComboBoxItem Content="100%"/>
                                        </ComboBox>
                                    </StackPanel>

                                    <StackPanel Grid.Row="3" Grid.Column="2">
                                        <TextBlock x:Name="LblTraffic" Text="Traffic Density" FontSize="12" Foreground="#94A3B8" Margin="0,0,0,5"/>
                                        <ComboBox x:Name="CmbTraffic" FlowDirection="LeftToRight">
                                            <ComboBoxItem Content="50%"/>
                                            <ComboBoxItem Content="75%"/>
                                            <ComboBoxItem Content="85%"/>
                                            <ComboBoxItem Content="100%"/>
                                        </ComboBox>
                                    </StackPanel>
                                </Grid>
                            </Border>

                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="Auto"/>
                                    <ColumnDefinition Width="10"/>
                                    <ColumnDefinition Width="Auto"/>
                                    <ColumnDefinition Width="*"/>
                                </Grid.ColumnDefinitions>
                                <Button x:Name="BtnSaveGfx" Grid.Column="0" Content="Save Settings" Style="{StaticResource AccentBtn}"/>
                                <Button x:Name="BtnOpenIni" Grid.Column="2" Content="Open settings.ini" Style="{StaticResource SubtleBtn}"/>
                                <TextBlock x:Name="TxtIniPath" Grid.Column="3" Text="" FontSize="11.5" Foreground="#64748B" VerticalAlignment="Center" Margin="12,0,0,0" TextTrimming="CharacterEllipsis" FlowDirection="LeftToRight"/>
                            </Grid>
                        </StackPanel>

                        <!-- PAGE 4: UPDATES -->
                        <StackPanel x:Name="PageUpdates" Visibility="Collapsed">
                            <TextBlock x:Name="TxtUpdHeader" Text="Updates" FontSize="18" FontWeight="SemiBold"/>
                            <TextBlock x:Name="TxtUpdSub" Text="..." FontSize="12.5" Foreground="#94A3B8" TextWrapping="Wrap" Margin="0,3,0,16"/>

                            <Border Background="#121722" BorderBrush="#212A3B" BorderThickness="1" CornerRadius="8" Padding="18" Margin="0,0,0,14">
                                <StackPanel>
                                    <TextBlock x:Name="LblCurVer" Text="Installed Version" FontSize="12" Foreground="#94A3B8"/>
                                    <TextBlock x:Name="TxtCurVerVal" Text="v0.8" FontSize="18" FontWeight="Bold" Foreground="#38BDF8" Margin="0,3,0,10" FlowDirection="LeftToRight"/>
                                    <TextBlock x:Name="TxtUpdStatus" Text="..." FontSize="13" Foreground="#DCE3EE" TextWrapping="Wrap"/>
                                    <ProgressBar x:Name="PrgUpdate" Height="5" Margin="0,12,0,0" Background="#1C2434" Foreground="#0EA5E9" BorderThickness="0" Visibility="Collapsed" IsIndeterminate="True"/>
                                </StackPanel>
                            </Border>

                            <WrapPanel Orientation="Horizontal">
                                <Button x:Name="BtnCheckUpd" Content="Check for Updates" Style="{StaticResource AccentBtn}" Margin="0,0,10,0"/>
                                <Button x:Name="BtnApplyUpd" Content="Download &amp; Install" Style="{StaticResource SubtleBtn}" IsEnabled="False"/>
                            </WrapPanel>
                        </StackPanel>
                    </Grid>
                </ScrollViewer>
            </Grid>

            <!-- Bottom Status Bar -->
            <Border x:Name="FooterBar" Grid.Row="2" Background="#0E121A" BorderBrush="#1C2331" BorderThickness="0,1,0,0" Padding="16,0">
                <Grid>
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <TextBlock x:Name="TxtStatus" Grid.Column="0" Text="Ready" FontSize="12" Foreground="#94A3B8" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                    <TextBlock Grid.Column="1" Text="github.com/Tetn5/GTA6-Arabic" FontSize="11.5" Foreground="#475569" VerticalAlignment="Center" FlowDirection="LeftToRight"/>
                </Grid>
            </Border>
        </Grid>
    </Border>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [Windows.Markup.XamlReader]::Load($reader)

# Bind Controls
$CtrlNames = @(
    "TitleBar","TxtWinTitle","TxtVerBadge","BtnLangToggle","BtnMin","BtnMax","BtnClose",
    "MainGrid","NavSetup","NavFonts","NavGraphics","NavUpdates","BtnSyncSide","BtnPlaySide",
    "PageSetup","PageFonts","PageGraphics","PageUpdates",
    "LblSecVodka","TxtVodkaPath","BtnOpenMods","BtnBrowseVodka",
    "LblSecMode","CardModeFull","CardModeSubs","CardModeOff","DotFull","DotSubs","DotOff",
    "TxtModeFullTitle","TxtModeFullDesc","TxtModeSubsTitle","TxtModeSubsDesc","TxtModeOffTitle","TxtModeOffDesc",
    "LblModStatus","TxtModStatusVal","LblFontNow","TxtFontNowVal",
    "TxtFontsHeader","TxtFontsSub","LstFonts","BtnAddFont","TxtPreviewLabel","BtnOpenPrev","ImgFontPreview","TxtSampleLabel","TxtSampleText",
    "TxtGfxHeader","TxtGfxSub","LblDisplay","LblFps","LblUpscaler","LblUpMode","LblFg","LblBlur","LblCrowd","LblTraffic",
    "CmbDisplay","CmbFps","CmbUpscaler","CmbUpscalerMode","CmbFg","CmbBlur","CmbCrowd","CmbTraffic","BtnSaveGfx","BtnOpenIni","TxtIniPath",
    "TxtUpdHeader","TxtUpdSub","LblCurVer","TxtCurVerVal","TxtUpdStatus","PrgUpdate","BtnCheckUpd","BtnApplyUpd","FooterBar","TxtStatus"
)
$UI = @{}
foreach ($n in $CtrlNames) {
    $c = $win.FindName($n)
    if (-not $c) { throw "Missing XAML control: $n" }
    $UI[$n] = $c
}

# Load Preview Image safely without locking file
$PreviewFile = Join-Path $RootDir "font_preview.png"
if (Test-Path $PreviewFile) {
    try {
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.UriSource = New-Object System.Uri($PreviewFile)
        $bmp.EndInit()
        $bmp.Freeze()
        $UI["ImgFontPreview"].Source = $bmp
    } catch {}
}

# State
$Script:State = @{
    Cfg       = Read-Cfg
    VodkaDir  = Find-VodkaDir
    Ver       = if (Test-Path (Join-Path $RootDir "version.txt")) { (Get-Content (Join-Path $RootDir "version.txt") -Raw).Trim() } else { "v0.8" }
    UiLang    = "ar"
    Mode      = "full"
    Font      = "ibm_plex"
    SuppressFontEvent = $false
    LatestAssetUrl    = ""
    LatestTag         = ""
}
if ($Script:State.Cfg["ui_lang"] -in @("ar","en")) { $Script:State.UiLang = $Script:State.Cfg["ui_lang"] }
if ($Script:State.Cfg["mode"] -in @("full","subs","disabled")) { $Script:State.Mode = $Script:State.Cfg["mode"] }
if ($Script:State.Cfg["font"]) { $Script:State.Font = $Script:State.Cfg["font"] }

function T($key) { return $I18N[$Script:State.UiLang][$key] }

function Save-State {
    $Script:State.Cfg["ui_lang"]   = $Script:State.UiLang
    $Script:State.Cfg["mode"]      = $Script:State.Mode
    $Script:State.Cfg["font"]      = $Script:State.Font
    $Script:State.Cfg["vodka_dir"] = $Script:State.VodkaDir
    Write-Cfg $Script:State.Cfg
}

function Apply-Language {
    $isAr = ($Script:State.UiLang -eq "ar")
    $dir = if ($isAr) { [System.Windows.FlowDirection]::RightToLeft } else { [System.Windows.FlowDirection]::LeftToRight }
    $UI["MainGrid"].FlowDirection = $dir
    $UI["FooterBar"].FlowDirection = $dir
    $UI["TxtStatus"].Text = T "MsgReady"

    $win.Title                    = T "AppTitle"
    $UI["TxtWinTitle"].Text       = T "AppTitle"
    $UI["BtnLangToggle"].Content  = T "LangToggle"
    $UI["NavSetup"].Content       = T "NavSetup"
    $UI["NavFonts"].Content       = T "NavFonts"
    $UI["NavGraphics"].Content    = T "NavGraphics"
    $UI["NavUpdates"].Content     = T "NavUpdates"
    $UI["BtnPlaySide"].Content    = T "PlayBtn"
    $UI["BtnSyncSide"].Content    = T "SyncBtn"

    $UI["LblSecVodka"].Text       = T "SecVodka"
    $UI["BtnBrowseVodka"].Content = T "BtnBrowse"
    $UI["BtnOpenMods"].Content    = T "BtnOpenMods"
    $UI["LblSecMode"].Text        = T "SecMode"
    $UI["TxtModeFullTitle"].Text  = T "ModeFullTitle"
    $UI["TxtModeFullDesc"].Text   = T "ModeFullDesc"
    $UI["TxtModeSubsTitle"].Text  = T "ModeSubsTitle"
    $UI["TxtModeSubsDesc"].Text   = T "ModeSubsDesc"
    $UI["TxtModeOffTitle"].Text   = T "ModeOffTitle"
    $UI["TxtModeOffDesc"].Text    = T "ModeOffDesc"
    $UI["LblModStatus"].Text      = T "LblModStatus"
    $UI["LblFontNow"].Text        = T "LblFontNow"

    $UI["TxtFontsHeader"].Text    = T "FontsHeader"
    $UI["TxtFontsSub"].Text       = T "FontsSub"
    $UI["BtnAddFont"].Content     = T "BtnAddFont"
    $UI["TxtPreviewLabel"].Text   = T "PreviewLabel"
    $UI["BtnOpenPrev"].Content    = T "BtnOpenPrev"
    $UI["TxtSampleLabel"].Text    = T "SampleLabel"
    $UI["TxtSampleText"].Text     = T "SampleText"

    $UI["TxtGfxHeader"].Text      = T "GfxHeader"
    $UI["TxtGfxSub"].Text         = T "GfxSub"
    $UI["LblDisplay"].Text        = T "LblDisplay"
    $UI["LblFps"].Text            = T "LblFps"
    $UI["LblUpscaler"].Text       = T "LblUpscaler"
    $UI["LblUpMode"].Text         = T "LblUpMode"
    $UI["LblFg"].Text             = T "LblFg"
    $UI["LblBlur"].Text           = T "LblBlur"
    $UI["LblCrowd"].Text          = T "LblCrowd"
    $UI["LblTraffic"].Text        = T "LblTraffic"
    $UI["BtnSaveGfx"].Content     = T "BtnSaveGfx"
    $UI["BtnOpenIni"].Content     = T "BtnOpenIni"

    $UI["TxtUpdHeader"].Text      = T "UpdHeader"
    $UI["TxtUpdSub"].Text         = T "UpdSub"
    $UI["LblCurVer"].Text         = T "LblCurVer"
    $UI["BtnCheckUpd"].Content    = T "BtnCheckUpd"
    $UI["BtnApplyUpd"].Content    = T "BtnApplyUpd"
    if (-not $Script:State.LatestTag) { $UI["TxtUpdStatus"].Text = T "UpdIdle" }
    Refresh-UI
}

function Update-ModeCards {
    $m = $Script:State.Mode
    $accent = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#38BDF8")
    $muted  = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#475569")
    $trans  = [System.Windows.Media.Brushes]::Transparent

    $UI["CardModeFull"].Tag = if ($m -eq "full") { "Selected" } else { "" }
    $UI["CardModeSubs"].Tag = if ($m -eq "subs") { "Selected" } else { "" }
    $UI["CardModeOff"].Tag  = if ($m -eq "disabled") { "Selected" } else { "" }

    $UI["DotFull"].Fill   = if ($m -eq "full") { $accent } else { $trans }
    $UI["DotFull"].Stroke = if ($m -eq "full") { $accent } else { $muted }
    $UI["DotFull"].StrokeThickness = 1.5

    $UI["DotSubs"].Fill   = if ($m -eq "subs") { $accent } else { $trans }
    $UI["DotSubs"].Stroke = if ($m -eq "subs") { $accent } else { $muted }
    $UI["DotSubs"].StrokeThickness = 1.5

    $UI["DotOff"].Fill    = if ($m -eq "disabled") { $accent } else { $trans }
    $UI["DotOff"].Stroke  = if ($m -eq "disabled") { $accent } else { $muted }
    $UI["DotOff"].StrokeThickness = 1.5
}

function Select-Combo($cmb, $val) {
    foreach ($it in $cmb.Items) {
        if ($it.Content -eq $val) { $cmb.SelectedItem = $it; return }
    }
    if ($cmb.Items.Count -gt 0 -and $cmb.SelectedIndex -lt 0) { $cmb.SelectedIndex = 0 }
}

function Refresh-UI {
    $UI["TxtVerBadge"].Text  = $Script:State.Ver
    $UI["TxtCurVerVal"].Text = $Script:State.Ver

    if ($Script:State.VodkaDir -and (Test-Path $Script:State.VodkaDir)) {
        $UI["TxtVodkaPath"].Text = $Script:State.VodkaDir
        $UI["TxtModStatusVal"].Text = T "StatusSynced"
        $UI["BtnOpenMods"].IsEnabled = $true
    } else {
        $UI["TxtVodkaPath"].Text = T "NotSet"
        $UI["TxtModStatusVal"].Text = T "StatusNoVodka"
        $UI["BtnOpenMods"].IsEnabled = $false
    }

    $UI["TxtFontNowVal"].Text = $Script:State.Font
    Update-ModeCards

    # Fonts List
    $Script:State.SuppressFontEvent = $true
    $UI["LstFonts"].Items.Clear()
    $fontsDir = Join-Path $LocalModsDir "arabic_data\fonts"
    if (Test-Path $fontsDir) {
        foreach ($f in Get-ChildItem $fontsDir -Filter "ar_font_*.bin" | Sort-Object Name) {
            $name = $f.BaseName -replace '^ar_font_',''
            [void]$UI["LstFonts"].Items.Add($name)
            if ($name -eq $Script:State.Font) { $UI["LstFonts"].SelectedItem = $name }
        }
    }
    $Script:State.SuppressFontEvent = $false

    # Port settings.ini
    $ini = Find-SettingsIni $Script:State.VodkaDir
    if ($ini) {
        $UI["TxtIniPath"].Text = $ini
        $UI["BtnOpenIni"].IsEnabled = $true
        $rawIni = Get-Content $ini -Raw
        foreach ($pair in @(
            @("display_mode","CmbDisplay"), @("frame_rate","CmbFps"),
            @("upscaler","CmbUpscaler"), @("upscaler_mode","CmbUpscalerMode"),
            @("frame_generation","CmbFg"), @("motion_blur","CmbBlur"),
            @("crowd_density","CmbCrowd"), @("traffic_density","CmbTraffic")
        )) {
            $k = $pair[0]
            if ($rawIni -match "(?m)^\s*$k\s*=\s*(.+)$") {
                Select-Combo $UI[$pair[1]] $matches[1].Trim()
            } else {
                Select-Combo $UI[$pair[1]] ""
            }
        }
    } else {
        $UI["TxtIniPath"].Text = T "MsgNoIni"
        $UI["BtnOpenIni"].IsEnabled = $false
    }
}

function Switch-Page($pageName, $navBtn) {
    foreach ($p in @("PageSetup","PageFonts","PageGraphics","PageUpdates")) {
        $UI[$p].Visibility = if ($p -eq $pageName) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
    }
    foreach ($n in @("NavSetup","NavFonts","NavGraphics","NavUpdates")) {
        $UI[$n].Tag = if ($UI[$n] -eq $navBtn) { "Active" } else { "" }
    }
}

# ---------------------------------------------------------------------------
# Event Handlers (Instant In-Process Execution)
# ---------------------------------------------------------------------------
$UI["TitleBar"].Add_MouseLeftButtonDown({
    if ($_.ClickCount -eq 2) {
        $win.WindowState = if ($win.WindowState -eq "Maximized") { "Normal" } else { "Maximized" }
    } else {
        $win.DragMove()
    }
})
$UI["BtnMin"].Add_Click({ $win.WindowState = "Minimized" })
$UI["BtnMax"].Add_Click({ $win.WindowState = if ($win.WindowState -eq "Maximized") { "Normal" } else { "Maximized" } })
$UI["BtnClose"].Add_Click({ $win.Close() })

$UI["BtnLangToggle"].Add_Click({
    $Script:State.UiLang = if ($Script:State.UiLang -eq "ar") { "en" } else { "ar" }
    Save-State
    Apply-Language
})

$UI["NavSetup"].Add_Click({ Switch-Page "PageSetup" $UI["NavSetup"] })
$UI["NavFonts"].Add_Click({ Switch-Page "PageFonts" $UI["NavFonts"] })
$UI["NavGraphics"].Add_Click({ Switch-Page "PageGraphics" $UI["NavGraphics"] })
$UI["NavUpdates"].Add_Click({ Switch-Page "PageUpdates" $UI["NavUpdates"] })

$UI["BtnBrowseVodka"].Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = T "SecVodka"
    $dlg.ShowNewFolderButton = $false
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $Script:State.VodkaDir = $dlg.SelectedPath
        Save-State
        [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $Script:State.Font -FullCopy)
        Refresh-UI
        $UI["TxtStatus"].Text = "$(T 'MsgSynced') — $($Script:State.VodkaDir)"
    }
})

$UI["BtnOpenMods"].Add_Click({
    $m = Get-VodkaModsDir $Script:State.VodkaDir
    if ($m -and (Test-Path $m)) { Start-Process explorer.exe $m }
})

function Set-ModeInstant($newMode, $titleKey) {
    $Script:State.Mode = $newMode
    Save-State
    Update-ModeCards
    if ($Script:State.VodkaDir) {
        [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $Script:State.Font)
    }
    $UI["TxtStatus"].Text = "$(T 'MsgModeSet') $(T $titleKey)"
}

$UI["CardModeFull"].Add_Click({ Set-ModeInstant "full" "ModeFullTitle" })
$UI["CardModeSubs"].Add_Click({ Set-ModeInstant "subs" "ModeSubsTitle" })
$UI["CardModeOff"].Add_Click({  Set-ModeInstant "disabled" "ModeOffTitle" })

$UI["LstFonts"].Add_SelectionChanged({
    if ($Script:State.SuppressFontEvent -or -not $UI["LstFonts"].SelectedItem) { return }
    $f = [string]$UI["LstFonts"].SelectedItem
    $Script:State.Font = $f
    Save-State
    $UI["TxtFontNowVal"].Text = $f
    if ($Script:State.VodkaDir) {
        [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $Script:State.Font)
    }
    $UI["TxtStatus"].Text = "$(T 'MsgFontSet') $f"
})

$UI["BtnOpenPrev"].Add_Click({
    if (Test-Path $PreviewFile) { Start-Process $PreviewFile }
})

$UI["BtnAddFont"].Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = "Font Files (*.ttf;*.otf;*.bin)|*.ttf;*.otf;*.bin"
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    $file = $dlg.FileName
    $ext  = [IO.Path]::GetExtension($file).ToLowerInvariant()
    $stem = ([IO.Path]::GetFileNameWithoutExtension($file) -replace '[^a-zA-Z0-9_]+','_').ToLowerInvariant() -replace '^ar_font_',''
    $fontsDir = Join-Path $LocalModsDir "arabic_data\fonts"
    $outBin   = Join-Path $fontsDir "ar_font_$stem.bin"

    if ($ext -eq ".bin") {
        Copy-Item $file $outBin -Force
        $Script:State.Font = $stem
        Save-State
        if ($Script:State.VodkaDir) { [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $stem -FullCopy) }
        Refresh-UI
        $UI["TxtStatus"].Text = "$(T 'MsgFontAdded') $stem"
    } else {
        $UI["TxtStatus"].Text = T "MsgFontBuild"
        $UI["BtnAddFont"].IsEnabled = $false
        [System.Windows.Forms.Application]::DoEvents()
        try {
            $builder = Join-Path $RootDir "tools\build_comfort_fonts.py"
            $baseLaf = Join-Path $fontsDir "ar_font_ibm_plex.bin"
            $p = Start-Process -FilePath "python" -ArgumentList "`"$builder`" --base-laf1 `"$baseLaf`" --regular `"$file`" --bold `"$file`" --out `"$outBin`"" -NoNewWindow -Wait -PassThru
            if ($p.ExitCode -ne 0) { throw "build_comfort_fonts.py exited with code $($p.ExitCode)" }
            $Script:State.Font = $stem
            Save-State
            if ($Script:State.VodkaDir) { [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $stem -FullCopy) }
            Refresh-UI
            $UI["TxtStatus"].Text = "$(T 'MsgFontAdded') $stem"
        } catch {
            $UI["TxtStatus"].Text = "Error: $($_.Exception.Message)"
        } finally {
            $UI["BtnAddFont"].IsEnabled = $true
        }
    }
})

$UI["BtnSaveGfx"].Add_Click({
    $ini = Find-SettingsIni $Script:State.VodkaDir
    if (-not $ini) { $UI["TxtStatus"].Text = T "MsgNoIni"; return }
    $txt = Get-Content $ini -Raw
    foreach ($pair in @(
        @("display_mode", $UI["CmbDisplay"].SelectedItem.Content),
        @("frame_rate", $UI["CmbFps"].SelectedItem.Content),
        @("upscaler", $UI["CmbUpscaler"].SelectedItem.Content),
        @("upscaler_mode", $UI["CmbUpscalerMode"].SelectedItem.Content),
        @("frame_generation", $UI["CmbFg"].SelectedItem.Content),
        @("motion_blur", $UI["CmbBlur"].SelectedItem.Content),
        @("crowd_density", $UI["CmbCrowd"].SelectedItem.Content),
        @("traffic_density", $UI["CmbTraffic"].SelectedItem.Content)
    )) {
        $k = $pair[0]; $v = [string]$pair[1]
        if (-not $v) { continue }
        if ($txt -match "(?m)^\s*$([regex]::Escape($k))\s*=") {
            $txt = [regex]::Replace($txt, "(?m)^\s*$([regex]::Escape($k))\s*=.*", "$k = $v")
        } else {
            $txt += "`r`n$k = $v`r`n"
        }
    }
    Set-Content -LiteralPath $ini -Value $txt -NoNewline
    $UI["TxtStatus"].Text = T "MsgGfxSaved"
})

$UI["BtnOpenIni"].Add_Click({
    $ini = Find-SettingsIni $Script:State.VodkaDir
    if ($ini -and (Test-Path $ini)) { Start-Process notepad.exe $ini }
})

$UI["BtnSyncSide"].Add_Click({
    if (-not $Script:State.VodkaDir) { $UI["BtnBrowseVodka"].RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))); return }
    [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $Script:State.Font -FullCopy)
    $UI["TxtStatus"].Text = T "MsgSynced"
})

$UI["BtnPlaySide"].Add_Click({
    if (-not $Script:State.VodkaDir -or -not (Test-Path $Script:State.VodkaDir)) {
        $UI["BtnBrowseVodka"].RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        if (-not $Script:State.VodkaDir) { return }
    }
    [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $Script:State.Font)
    $vd = $Script:State.VodkaDir
    $playCmd = Join-Path $vd "Play-Vodka.cmd"
    $launcherExe = Join-Path $vd "vodka-launcher.exe"
    $vodkaExe = if (Test-Path (Join-Path $vd "target\release\vodka.exe")) { Join-Path $vd "target\release\vodka.exe" } else { Join-Path $vd "vodka.exe" }

    if (Test-Path $playCmd) {
        Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$playCmd`"" -WorkingDirectory $vd
    } elseif (Test-Path $launcherExe) {
        Start-Process -FilePath $launcherExe -WorkingDirectory $vd
    } elseif (Test-Path $vodkaExe) {
        $gp = ""
        if (Test-Path $VodkaAppCfg) { try { $gp = (Get-Content $VodkaAppCfg -Raw | ConvertFrom-Json).gamePath } catch {} }
        if ($gp) { Start-Process -FilePath $vodkaExe -ArgumentList "run `"$gp`"" -WorkingDirectory (Split-Path $vodkaExe) }
        else { Start-Process explorer.exe (Split-Path $vodkaExe) }
    }
    $UI["TxtStatus"].Text = T "MsgLaunched"
})

# Async Update Check via Background Runspace (keeps UI 60fps responsive)
$UI["BtnCheckUpd"].Add_Click({
    $UI["BtnCheckUpd"].IsEnabled = $false
    $UI["PrgUpdate"].Visibility  = [System.Windows.Visibility]::Visible
    $UI["TxtUpdStatus"].Text     = T "UpdChecking"

    $rs = [runspacefactory]::CreateRunspace()
    $rs.Open()
    $ps = [powershell]::Create().AddScript({
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/Tetn5/GTA6-Arabic/releases/latest" -Headers @{ "User-Agent" = "GTA6-Arabic-Launcher" }
        $asset = $rel.assets | Where-Object { $_.name -like "*.zip" } | Select-Object -First 1
        return @{ Tag = $rel.tag_name; Url = if ($asset) { $asset.browser_download_url } else { "" } }
    })
    $ps.Runspace = $rs
    $handle = $ps.BeginInvoke()

    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(120)
    $timer.Add_Tick({
        if ($handle.IsCompleted) {
            $timer.Stop()
            $UI["PrgUpdate"].Visibility = [System.Windows.Visibility]::Collapsed
            $UI["BtnCheckUpd"].IsEnabled = $true
            try {
                $res = $ps.EndInvoke($handle)[0]
                $vLoc = [version](($Script:State.Ver -replace '^v','') -replace '[^0-9.]','')
                $vRem = [version](($res.Tag -replace '^v','') -replace '[^0-9.]','')
                if ($vRem -gt $vLoc -and $res.Url) {
                    $Script:State.LatestTag = $res.Tag
                    $Script:State.LatestAssetUrl = $res.Url
                    $UI["TxtUpdStatus"].Text = "$(T 'UpdFound') $($res.Tag)"
                    $UI["BtnApplyUpd"].IsEnabled = $true
                } else {
                    $UI["TxtUpdStatus"].Text = "$(T 'UpdLatest') ($($Script:State.Ver))"
                    $UI["BtnApplyUpd"].IsEnabled = $false
                }
            } catch {
                $UI["TxtUpdStatus"].Text = "Error: $($_.Exception.Message)"
            } finally {
                $ps.Dispose(); $rs.Close(); $rs.Dispose()
            }
        }
    }.GetNewClosure())
    $timer.Start()
})

$UI["BtnApplyUpd"].Add_Click({
    $UI["BtnApplyUpd"].IsEnabled = $false
    $UI["BtnCheckUpd"].IsEnabled = $false
    $UI["PrgUpdate"].Visibility  = [System.Windows.Visibility]::Visible
    $UI["TxtUpdStatus"].Text     = T "UpdInstalling"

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
    $timer.Add_Tick({
        if ($handle.IsCompleted) {
            $timer.Stop()
            $UI["PrgUpdate"].Visibility = [System.Windows.Visibility]::Collapsed
            $UI["BtnCheckUpd"].IsEnabled = $true
            try {
                [void]$ps.EndInvoke($handle)
                $Script:State.Ver = $Script:State.LatestTag
                $UI["TxtUpdStatus"].Text = "$(T 'UpdDone') $($Script:State.Ver)"
                Refresh-UI
            } catch {
                $UI["TxtUpdStatus"].Text = "Error: $($_.Exception.Message)"
            } finally {
                $ps.Dispose(); $rs.Close(); $rs.Dispose()
            }
        }
    }.GetNewClosure())
    $timer.Start()
})

# Initial Sync & Render
if ($Script:State.VodkaDir) {
    [void](Sync-ModQuick $Script:State.VodkaDir $Script:State.Mode $Script:State.Font)
}
Apply-Language
$UI["TxtStatus"].Text = T "MsgReady"
[void]$win.ShowDialog()
