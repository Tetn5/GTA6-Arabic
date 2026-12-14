param(
    [Parameter(Mandatory=$true)][string]$RootDir
)

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms

$HelperPath = Join-Path $RootDir "tools\launcher_helper.ps1"

function Invoke-Helper {
    param([string]$Action, [string]$Arg1 = "", [string]$Arg2 = "")
    $argsList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $HelperPath, "-Action", $Action, "-RootDir", $RootDir)
    if ($Arg1 -ne "") { $argsList += @("-Arg1", $Arg1) }
    if ($Arg2 -ne "") { $argsList += @("-Arg2", $Arg2) }
    $out = & powershell @argsList 2>&1
    return ($out -join "`n")
}

[xml]$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="GTA VI Arabic Localization"
        Width="860" Height="560"
        MinWidth="820" MinHeight="520"
        WindowStartupLocation="CenterScreen"
        Background="#0F1218"
        Foreground="#E6EBF2"
        FontFamily="Segoe UI">

    <Window.Resources>
        <Style x:Key="NavBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#9AA5B8"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Height" Value="42"/>
            <Setter Property="HorizontalContentAlignment" Value="Left"/>
            <Setter Property="Padding" Value="16,0"/>
            <Setter Property="FontSize" Value="13.5"/>
            <Setter Property="FontWeight" Value="Medium"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Margin="8,2">
                            <ContentPresenter VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#1E2533"/>
                                <Setter Property="Foreground" Value="#E6EBF2"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="PrimaryBtn" TargetType="Button">
            <Setter Property="Background" Value="#0284C7"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Height" Value="40"/>
            <Setter Property="Padding" Value="18,0"/>
            <Setter Property="FontSize" Value="13.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#0EA5E9"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Background" Value="#263244"/>
                                <Setter Property="Foreground" Value="#6E7B91"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SecondaryBtn" TargetType="Button">
            <Setter Property="Background" Value="#1E2533"/>
            <Setter Property="Foreground" Value="#E6EBF2"/>
            <Setter Property="BorderBrush" Value="#2D374B"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Height" Value="36"/>
            <Setter Property="Padding" Value="14,0"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#273042"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="Card" TargetType="Border">
            <Setter Property="Background" Value="#161B24"/>
            <Setter Property="BorderBrush" Value="#252D3D"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="CornerRadius" Value="10"/>
            <Setter Property="Padding" Value="16"/>
        </Style>

        <Style TargetType="ComboBox">
            <Setter Property="Height" Value="32"/>
            <Setter Property="Background" Value="#1E2533"/>
            <Setter Property="Foreground" Value="#E6EBF2"/>
            <Setter Property="BorderBrush" Value="#2D374B"/>
            <Setter Property="Padding" Value="8,4"/>
            <Setter Property="FontSize" Value="13"/>
        </Style>
    </Window.Resources>

    <Grid>
        <Grid.ColumnDefinitions>
            <ColumnDefinition Width="220"/>
            <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <!-- Sidebar -->
        <Border Grid.Column="0" Background="#12161F" BorderBrush="#222938" BorderThickness="0,0,1,0">
            <DockPanel LastChildFill="True">
                <StackPanel DockPanel.Dock="Top" Margin="18,22,18,18">
                    <TextBlock Text="GTA VI ARABIC" FontSize="17" FontWeight="Bold" Foreground="#E6EBF2"/>
                    <TextBlock x:Name="TxtSidebarVer" Text="Release v0.8" FontSize="12" Foreground="#38BDF8" Margin="0,3,0,0"/>
                    <TextBlock Text="By Tetn_5" FontSize="11.5" Foreground="#6E7B91" Margin="0,2,0,0"/>
                </StackPanel>

                <Border DockPanel.Dock="Bottom" Padding="14,14" BorderBrush="#222938" BorderThickness="0,1,0,0">
                    <Button x:Name="BtnPlaySide" Content="Play GTA VI" Style="{StaticResource PrimaryBtn}" Height="42"/>
                </Border>

                <StackPanel Margin="0,4,0,0">
                    <Button x:Name="NavHome" Content="Home &amp; Status" Style="{StaticResource NavBtn}"/>
                    <Button x:Name="NavMode" Content="Localization Mode" Style="{StaticResource NavBtn}"/>
                    <Button x:Name="NavFonts" Content="Arabic Fonts" Style="{StaticResource NavBtn}"/>
                    <Button x:Name="NavPort" Content="Port &amp; Graphics" Style="{StaticResource NavBtn}"/>
                    <Button x:Name="NavUpdate" Content="Updates" Style="{StaticResource NavBtn}"/>
                </StackPanel>
            </DockPanel>
        </Border>

        <!-- Main Content -->
        <Grid Grid.Column="1" Margin="24,22,24,20">
            <Grid.RowDefinitions>
                <RowDefinition Height="*"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <!-- Page: Home -->
            <StackPanel x:Name="PageHome" Visibility="Visible">
                <TextBlock Text="Overview" FontSize="20" FontWeight="SemiBold" Margin="0,0,0,14"/>

                <Border Style="{StaticResource Card}" Margin="0,0,0,12">
                    <Grid>
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <StackPanel>
                            <TextBlock Text="VODKA Port Folder" FontSize="12" Foreground="#9AA5B8"/>
                            <TextBlock x:Name="TxtVodkaPath" Text="Not configured" FontSize="13.5" FontWeight="Medium" Margin="0,4,0,0" TextTrimming="CharacterEllipsis"/>
                        </StackPanel>
                        <Button x:Name="BtnBrowseVodka" Grid.Column="1" Content="Select Folder" Style="{StaticResource SecondaryBtn}" VerticalAlignment="Center" Margin="12,0,0,0"/>
                    </Grid>
                </Border>

                <Grid Margin="0,0,0,12">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="12"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <Border Grid.Column="0" Style="{StaticResource Card}">
                        <StackPanel>
                            <TextBlock Text="Active Mode" FontSize="12" Foreground="#9AA5B8"/>
                            <TextBlock x:Name="TxtActiveMode" Text="Full Arabic" FontSize="15" FontWeight="SemiBold" Foreground="#38BDF8" Margin="0,6,0,0"/>
                            <TextBlock x:Name="TxtActiveModeSub" Text="Menus, Phone, Map &amp; Subtitles" FontSize="12" Foreground="#7D899E" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Border>
                    <Border Grid.Column="2" Style="{StaticResource Card}">
                        <StackPanel>
                            <TextBlock Text="Active Font" FontSize="12" Foreground="#9AA5B8"/>
                            <TextBlock x:Name="TxtActiveFont" Text="ibm_plex" FontSize="15" FontWeight="SemiBold" Foreground="#E6EBF2" Margin="0,6,0,0"/>
                            <TextBlock Text="Scaleform LAF1 Font Pack" FontSize="12" Foreground="#7D899E" Margin="0,3,0,0"/>
                        </StackPanel>
                    </Border>
                </Grid>

                <Border Style="{StaticResource Card}">
                    <DockPanel>
                        <StackPanel DockPanel.Dock="Left">
                            <TextBlock Text="Ready to Launch" FontSize="14.5" FontWeight="SemiBold"/>
                            <TextBlock Text="Automatically syncs the DLL mod and packs into your VODKA mods folder before launch." FontSize="12" Foreground="#9AA5B8" Margin="0,4,0,0"/>
                        </StackPanel>
                        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                            <Button x:Name="BtnSyncOnly" Content="Sync Files" Style="{StaticResource SecondaryBtn}" Margin="0,0,8,0"/>
                            <Button x:Name="BtnPlayMain" Content="Play GTA VI" Style="{StaticResource PrimaryBtn}"/>
                        </StackPanel>
                    </DockPanel>
                </Border>
            </StackPanel>

            <!-- Page: Mode -->
            <StackPanel x:Name="PageMode" Visibility="Collapsed">
                <TextBlock Text="Localization Mode" FontSize="20" FontWeight="SemiBold" Margin="0,0,0,6"/>
                <TextBlock Text="Choose how the Arabic localization mod runs inside VODKA." FontSize="12.5" Foreground="#9AA5B8" Margin="0,0,0,16"/>

                <Border Style="{StaticResource Card}" Margin="0,0,0,10">
                    <RadioButton x:Name="RadFull" GroupName="ModMode" Foreground="#E6EBF2" FontSize="14" FontWeight="SemiBold">
                        <StackPanel Margin="6,0,0,0">
                            <TextBlock Text="Full Arabic (Recommended)" FontSize="14" FontWeight="SemiBold"/>
                            <TextBlock Text="Replaces French language slot (fr-FR) with full Arabic menus, HUD, phone, map, and subtitles. English remains untouched." FontSize="12" Foreground="#9AA5B8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </RadioButton>
                </Border>

                <Border Style="{StaticResource Card}" Margin="0,0,0,10">
                    <RadioButton x:Name="RadSubs" GroupName="ModMode" Foreground="#E6EBF2" FontSize="14" FontWeight="SemiBold">
                        <StackPanel Margin="6,0,0,0">
                            <TextBlock Text="Arabic Subtitles Only" FontSize="14" FontWeight="SemiBold"/>
                            <TextBlock Text="Keeps all menus, HUD, map, and phone in English (en-US) while showing Arabic RTL subtitles for story, cutscenes, and dialogue." FontSize="12" Foreground="#9AA5B8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </RadioButton>
                </Border>

                <Border Style="{StaticResource Card}" Margin="0,0,0,16">
                    <RadioButton x:Name="RadDisabled" GroupName="ModMode" Foreground="#E6EBF2" FontSize="14" FontWeight="SemiBold">
                        <StackPanel Margin="6,0,0,0">
                            <TextBlock Text="Disabled" FontSize="14" FontWeight="SemiBold"/>
                            <TextBlock Text="Temporarily disables the Arabic DLL without deleting your packs or custom fonts." FontSize="12" Foreground="#9AA5B8" TextWrapping="Wrap" Margin="0,3,0,0"/>
                        </StackPanel>
                    </RadioButton>
                </Border>

                <Button x:Name="BtnApplyMode" Content="Apply Mode" Style="{StaticResource PrimaryBtn}" HorizontalAlignment="Left"/>
            </StackPanel>

            <!-- Page: Fonts -->
            <Grid x:Name="PageFonts" Visibility="Collapsed">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>
                <StackPanel Grid.Row="0" Margin="0,0,0,12">
                    <TextBlock Text="Arabic Fonts Manager" FontSize="20" FontWeight="SemiBold"/>
                    <TextBlock Text="Select a built-in font or add your own .bin (LAF1) or .ttf / .otf font file." FontSize="12.5" Foreground="#9AA5B8" Margin="0,4,0,0"/>
                </StackPanel>

                <Border Grid.Row="1" Style="{StaticResource Card}" Padding="8" Margin="0,0,0,12">
                    <ListBox x:Name="LstFonts" Background="Transparent" BorderThickness="0" Foreground="#E6EBF2" FontSize="13.5"/>
                </Border>

                <StackPanel Grid.Row="2" Orientation="Horizontal">
                    <Button x:Name="BtnApplyFont" Content="Activate Font" Style="{StaticResource PrimaryBtn}" Margin="0,0,10,0"/>
                    <Button x:Name="BtnAddFont" Content="Add Custom Font (.bin / .ttf)" Style="{StaticResource SecondaryBtn}" Margin="0,0,10,0"/>
                    <Button x:Name="BtnPreviewFont" Content="Preview Fonts" Style="{StaticResource SecondaryBtn}"/>
                </StackPanel>
            </Grid>

            <!-- Page: Port & Graphics -->
            <StackPanel x:Name="PagePort" Visibility="Collapsed">
                <TextBlock Text="Port &amp; Graphics Settings" FontSize="20" FontWeight="SemiBold" Margin="0,0,0,4"/>
                <TextBlock x:Name="TxtPortIniPath" Text="Settings file: checking..." FontSize="12" Foreground="#9AA5B8" Margin="0,0,0,14"/>

                <Border Style="{StaticResource Card}" Margin="0,0,0,14">
                    <Grid>
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="160"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="24"/>
                            <ColumnDefinition Width="160"/>
                            <ColumnDefinition Width="*"/>
                        </Grid.ColumnDefinitions>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="42"/>
                            <RowDefinition Height="42"/>
                            <RowDefinition Height="42"/>
                            <RowDefinition Height="42"/>
                        </Grid.RowDefinitions>

                        <TextBlock Grid.Row="0" Grid.Column="0" Text="Display Mode" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbDisplay" Grid.Row="0" Grid.Column="1" VerticalAlignment="Center">
                            <ComboBoxItem Content="borderless"/>
                            <ComboBoxItem Content="fullscreen"/>
                            <ComboBoxItem Content="windowed"/>
                        </ComboBox>

                        <TextBlock Grid.Row="0" Grid.Column="3" Text="Frame Rate Cap" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbFps" Grid.Row="0" Grid.Column="4" VerticalAlignment="Center">
                            <ComboBoxItem Content="30"/>
                            <ComboBoxItem Content="60"/>
                            <ComboBoxItem Content="120"/>
                            <ComboBoxItem Content="unlimited"/>
                        </ComboBox>

                        <TextBlock Grid.Row="1" Grid.Column="0" Text="Upscaler" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbUpscaler" Grid.Row="1" Grid.Column="1" VerticalAlignment="Center">
                            <ComboBoxItem Content="dlss"/>
                            <ComboBoxItem Content="fsr"/>
                            <ComboBoxItem Content="xess"/>
                            <ComboBoxItem Content="off"/>
                        </ComboBox>

                        <TextBlock Grid.Row="1" Grid.Column="3" Text="Upscaler Mode" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbUpscalerMode" Grid.Row="1" Grid.Column="4" VerticalAlignment="Center">
                            <ComboBoxItem Content="quality"/>
                            <ComboBoxItem Content="balanced"/>
                            <ComboBoxItem Content="performance"/>
                            <ComboBoxItem Content="dlaa"/>
                        </ComboBox>

                        <TextBlock Grid.Row="2" Grid.Column="0" Text="Frame Generation" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbFg" Grid.Row="2" Grid.Column="1" VerticalAlignment="Center">
                            <ComboBoxItem Content="off"/>
                            <ComboBoxItem Content="2x"/>
                            <ComboBoxItem Content="3x"/>
                            <ComboBoxItem Content="4x"/>
                        </ComboBox>

                        <TextBlock Grid.Row="2" Grid.Column="3" Text="Motion Blur" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbBlur" Grid.Row="2" Grid.Column="4" VerticalAlignment="Center">
                            <ComboBoxItem Content="off"/>
                            <ComboBoxItem Content="on"/>
                        </ComboBox>

                        <TextBlock Grid.Row="3" Grid.Column="0" Text="Crowd Density" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbCrowd" Grid.Row="3" Grid.Column="1" VerticalAlignment="Center">
                            <ComboBoxItem Content="50%"/>
                            <ComboBoxItem Content="75%"/>
                            <ComboBoxItem Content="85%"/>
                            <ComboBoxItem Content="100%"/>
                        </ComboBox>

                        <TextBlock Grid.Row="3" Grid.Column="3" Text="Traffic Density" VerticalAlignment="Center" Foreground="#CBD5E1"/>
                        <ComboBox x:Name="CmbTraffic" Grid.Row="3" Grid.Column="4" VerticalAlignment="Center">
                            <ComboBoxItem Content="50%"/>
                            <ComboBoxItem Content="75%"/>
                            <ComboBoxItem Content="85%"/>
                            <ComboBoxItem Content="100%"/>
                        </ComboBox>
                    </Grid>
                </Border>

                <Button x:Name="BtnSavePort" Content="Save Graphics Settings" Style="{StaticResource PrimaryBtn}" HorizontalAlignment="Left"/>
            </StackPanel>

            <!-- Page: Updates -->
            <StackPanel x:Name="PageUpdate" Visibility="Collapsed">
                <TextBlock Text="Updates" FontSize="20" FontWeight="SemiBold" Margin="0,0,0,6"/>
                <TextBlock Text="Check GitHub (Tetn5/GTA6-Arabic) for newer localization packs and launcher updates. Custom fonts are preserved." FontSize="12.5" Foreground="#9AA5B8" TextWrapping="Wrap" Margin="0,0,0,16"/>

                <Border Style="{StaticResource Card}" Margin="0,0,0,14">
                    <StackPanel>
                        <TextBlock Text="Installed Version" FontSize="12" Foreground="#9AA5B8"/>
                        <TextBlock x:Name="TxtUpdateLocalVer" Text="v0.8" FontSize="16" FontWeight="SemiBold" Margin="0,4,0,8"/>
                        <TextBlock x:Name="TxtUpdateStatus" Text="Click 'Check for Updates' to check GitHub." FontSize="13" Foreground="#CBD5E1"/>
                    </StackPanel>
                </Border>

                <StackPanel Orientation="Horizontal">
                    <Button x:Name="BtnCheckUpdate" Content="Check for Updates" Style="{StaticResource PrimaryBtn}" Margin="0,0,10,0"/>
                    <Button x:Name="BtnInstallUpdate" Content="Download &amp; Install Update" Style="{StaticResource SecondaryBtn}" IsEnabled="False"/>
                </StackPanel>
            </StackPanel>

            <!-- Status Bar -->
            <TextBlock x:Name="TxtFooterStatus" Grid.Row="1" Text="Ready" FontSize="12" Foreground="#7D899E" Margin="0,12,0,0"/>
        </Grid>
    </Grid>
</Window>
"@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$win = [Windows.Markup.XamlReader]::Load($reader)

$NavHome   = $win.FindName("NavHome")
$NavMode   = $win.FindName("NavMode")
$NavFonts  = $win.FindName("NavFonts")
$NavPort   = $win.FindName("NavPort")
$NavUpdate = $win.FindName("NavUpdate")

$PageHome   = $win.FindName("PageHome")
$PageMode   = $win.FindName("PageMode")
$PageFonts  = $win.FindName("PageFonts")
$PagePort   = $win.FindName("PagePort")
$PageUpdate = $win.FindName("PageUpdate")

$TxtSidebarVer     = $win.FindName("TxtSidebarVer")
$TxtVodkaPath      = $win.FindName("TxtVodkaPath")
$TxtActiveMode     = $win.FindName("TxtActiveMode")
$TxtActiveModeSub  = $win.FindName("TxtActiveModeSub")
$TxtActiveFont     = $win.FindName("TxtActiveFont")
$TxtFooterStatus   = $win.FindName("TxtFooterStatus")
$TxtPortIniPath    = $win.FindName("TxtPortIniPath")
$TxtUpdateLocalVer = $win.FindName("TxtUpdateLocalVer")
$TxtUpdateStatus   = $win.FindName("TxtUpdateStatus")

$RadFull     = $win.FindName("RadFull")
$RadSubs     = $win.FindName("RadSubs")
$RadDisabled = $win.FindName("RadDisabled")
$LstFonts    = $win.FindName("LstFonts")

$CmbDisplay      = $win.FindName("CmbDisplay")
$CmbFps          = $win.FindName("CmbFps")
$CmbUpscaler     = $win.FindName("CmbUpscaler")
$CmbUpscalerMode = $win.FindName("CmbUpscalerMode")
$CmbFg           = $win.FindName("CmbFg")
$CmbBlur         = $win.FindName("CmbBlur")
$CmbCrowd        = $win.FindName("CmbCrowd")
$CmbTraffic      = $win.FindName("CmbTraffic")

$BtnPlaySide     = $win.FindName("BtnPlaySide")
$BtnPlayMain     = $win.FindName("BtnPlayMain")
$BtnSyncOnly     = $win.FindName("BtnSyncOnly")
$BtnBrowseVodka  = $win.FindName("BtnBrowseVodka")
$BtnApplyMode    = $win.FindName("BtnApplyMode")
$BtnApplyFont    = $win.FindName("BtnApplyFont")
$BtnAddFont      = $win.FindName("BtnAddFont")
$BtnPreviewFont  = $win.FindName("BtnPreviewFont")
$BtnSavePort     = $win.FindName("BtnSavePort")
$BtnCheckUpdate  = $win.FindName("BtnCheckUpdate")
$BtnInstallUpdate = $win.FindName("BtnInstallUpdate")

function Show-Page($targetPage, $activeNav) {
    foreach ($p in @($PageHome, $PageMode, $PageFonts, $PagePort, $PageUpdate)) {
        $p.Visibility = [System.Windows.Visibility]::Collapsed
    }
    foreach ($n in @($NavHome, $NavMode, $NavFonts, $NavPort, $NavUpdate)) {
        $n.Background = [System.Windows.Media.Brushes]::Transparent
        $n.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#9AA5B8")
    }
    $targetPage.Visibility = [System.Windows.Visibility]::Visible
    $activeNav.Background = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#1E2533")
    $activeNav.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString("#38BDF8")
}

function Select-ComboValue($cmb, $val) {
    foreach ($item in $cmb.Items) {
        if ($item.Content -eq $val) {
            $cmb.SelectedItem = $item
            return
        }
    }
    if ($cmb.Items.Count -gt 0) { $cmb.SelectedIndex = 0 }
}

function Refresh-State {
    $raw = Invoke-Helper -Action "status"
    $st = @{}
    foreach ($line in ($raw -split "`r?`n")) {
        if ($line -match '^([^=]+)=(.*)$') { $st[$matches[1]] = $matches[2] }
    }
    $ver = if ($st["VER"]) { $st["VER"] } else { "v0.8" }
    $vodka = $st["VODKA"]
    $mode = if ($st["MODE"]) { $st["MODE"] } else { "full" }
    $font = if ($st["FONT"]) { $st["FONT"] } else { "ibm_plex" }

    $TxtSidebarVer.Text = "Release $ver"
    $TxtUpdateLocalVer.Text = $ver
    $TxtVodkaPath.Text = if ($vodka) { $vodka } else { "Not configured - click Select Folder" }
    $TxtActiveFont.Text = $font

    if ($mode -eq "subs") {
        $TxtActiveMode.Text = "Subtitles Only"
        $TxtActiveModeSub.Text = "English UI + Arabic Subtitles"
        $RadSubs.IsChecked = $true
    } elseif ($mode -eq "disabled") {
        $TxtActiveMode.Text = "Disabled"
        $TxtActiveModeSub.Text = "Original game language"
        $RadDisabled.IsChecked = $true
    } else {
        $TxtActiveMode.Text = "Full Arabic"
        $TxtActiveModeSub.Text = "Menus, Phone, Map & Subtitles"
        $RadFull.IsChecked = $true
    }

    # Fonts
    $LstFonts.Items.Clear()
    $fRaw = Invoke-Helper -Action "list-fonts"
    foreach ($line in ($fRaw -split "`r?`n")) {
        if ($line -match '^\d+\|(.+)$') {
            $fn = $matches[1].Trim()
            [void]$LstFonts.Items.Add($fn)
            if ($fn -eq $font) { $LstFonts.SelectedItem = $fn }
        }
    }

    # Port settings
    $pRaw = Invoke-Helper -Action "get-port-settings"
    $ps = @{}
    foreach ($line in ($pRaw -split "`r?`n")) {
        if ($line -match '^([^=]+)=(.*)$') { $ps[$matches[1]] = $matches[2] }
    }
    if ($ps["INI"]) {
        $TxtPortIniPath.Text = "Settings file: $($ps['INI'])"
        Select-ComboValue $CmbDisplay $ps["display_mode"]
        Select-ComboValue $CmbFps $ps["frame_rate"]
        Select-ComboValue $CmbUpscaler $ps["upscaler"]
        Select-ComboValue $CmbUpscalerMode $ps["upscaler_mode"]
        Select-ComboValue $CmbFg $ps["frame_generation"]
        Select-ComboValue $CmbBlur $ps["motion_blur"]
        Select-ComboValue $CmbCrowd $ps["crowd_density"]
        Select-ComboValue $CmbTraffic $ps["traffic_density"]
    } else {
        $TxtPortIniPath.Text = "Settings file not found yet (launch the game once first)."
    }
}

$NavHome.Add_Click({ Show-Page $PageHome $NavHome })
$NavMode.Add_Click({ Show-Page $PageMode $NavMode })
$NavFonts.Add_Click({ Show-Page $PageFonts $NavFonts })
$NavPort.Add_Click({ Show-Page $PagePort $NavPort })
$NavUpdate.Add_Click({ Show-Page $PageUpdate $NavUpdate })

$BtnBrowseVodka.Add_Click({
    $TxtFooterStatus.Text = "Selecting VODKA folder..."
    $res = Invoke-Helper -Action "pick-vodka"
    if ($res) { $TxtFooterStatus.Text = "VODKA folder set and mod synced." } else { $TxtFooterStatus.Text = "Selection cancelled." }
    Refresh-State
})

$BtnSyncOnly.Add_Click({
    $TxtFooterStatus.Text = "Syncing mod files..."
    $res = Invoke-Helper -Action "sync"
    $TxtFooterStatus.Text = "Sync result: $res"
    Refresh-State
})

$LaunchAction = {
    $TxtFooterStatus.Text = "Syncing mod and launching VODKA..."
    $res = Invoke-Helper -Action "launch"
    $TxtFooterStatus.Text = "Launch status: $res"
}
$BtnPlaySide.Add_Click($LaunchAction)
$BtnPlayMain.Add_Click($LaunchAction)

$BtnApplyMode.Add_Click({
    $m = if ($RadSubs.IsChecked) { "subs" } elseif ($RadDisabled.IsChecked) { "disabled" } else { "full" }
    $res = Invoke-Helper -Action "sync" -Arg1 $m
    $TxtFooterStatus.Text = "Mode updated: $m ($res)"
    Refresh-State
})

$BtnApplyFont.Add_Click({
    if ($LstFonts.SelectedItem) {
        $f = [string]$LstFonts.SelectedItem
        $res = Invoke-Helper -Action "set-font" -Arg1 $f
        $TxtFooterStatus.Text = "Font activated: $f"
        Refresh-State
    }
})

$BtnAddFont.Add_Click({
    $TxtFooterStatus.Text = "Select font file (.bin / .ttf / .otf)..."
    $res = Invoke-Helper -Action "add-font"
    $TxtFooterStatus.Text = "Add font: $res"
    Refresh-State
})

$BtnPreviewFont.Add_Click({
    $prev = Join-Path $RootDir "font_preview.png"
    if (Test-Path $prev) { Start-Process $prev }
})

$BtnSavePort.Add_Click({
    $pairs = @(
        @("display_mode", $CmbDisplay.SelectedItem.Content),
        @("frame_rate", $CmbFps.SelectedItem.Content),
        @("upscaler", $CmbUpscaler.SelectedItem.Content),
        @("upscaler_mode", $CmbUpscalerMode.SelectedItem.Content),
        @("frame_generation", $CmbFg.SelectedItem.Content),
        @("motion_blur", $CmbBlur.SelectedItem.Content),
        @("crowd_density", $CmbCrowd.SelectedItem.Content),
        @("traffic_density", $CmbTraffic.SelectedItem.Content)
    )
    foreach ($pair in $pairs) {
        if ($pair[1]) {
            [void](Invoke-Helper -Action "set-port-setting" -Arg1 $pair[0] -Arg2 ([string]$pair[1]))
        }
    }
    $TxtFooterStatus.Text = "Port & graphics settings saved."
})

$BtnCheckUpdate.Add_Click({
    $TxtUpdateStatus.Text = "Checking GitHub..."
    $res = (Invoke-Helper -Action "update").Trim()
    if ($res -match '^UP_TO_DATE:(.+)$') {
        $TxtUpdateStatus.Text = "You are on the latest version ($($matches[1]))."
        $BtnInstallUpdate.IsEnabled = $false
    } elseif ($res -match '^FOUND_UPDATE:([^|]+)') {
        $TxtUpdateStatus.Text = "Update available: $($matches[1])"
        $BtnInstallUpdate.IsEnabled = $true
    } else {
        $TxtUpdateStatus.Text = "Update check: $res"
    }
})

$BtnInstallUpdate.Add_Click({
    $TxtUpdateStatus.Text = "Downloading and installing update..."
    $res = Invoke-Helper -Action "update" -Arg1 "apply"
    $TxtUpdateStatus.Text = "Result: $res"
    $BtnInstallUpdate.IsEnabled = $false
    Refresh-State
})

Show-Page $PageHome $NavHome
Refresh-State
[void]$win.ShowDialog()
