#Requires -Version 5.1
# 直接執行 PS1 時自動要求系統管理員權限；封裝後的 EXE 另有 requireAdmin manifest。
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if (-not [string]::IsNullOrWhiteSpace($PSCommandPath)) {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile'
            '-ExecutionPolicy', 'Bypass'
            '-STA'
            '-File', ('"{0}"' -f $PSCommandPath)
        )
    }
    exit
}

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Ghost Devices"
        Width="920" Height="650" MinWidth="700" MinHeight="480"
        WindowStartupLocation="CenterScreen"
        Background="#F3F5F8">
    <Window.Resources>
        <Style TargetType="Button">
            <Setter Property="Padding" Value="18,8"/>
            <Setter Property="Margin" Value="0,0,8,0"/>
            <Setter Property="MinWidth" Value="100"/>
            <Setter Property="FontSize" Value="14"/>
        </Style>
        <Style TargetType="CheckBox">
            <Setter Property="VerticalAlignment" Value="Center"/>
        </Style>
    </Window.Resources>
    <Grid Margin="22">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <Grid Grid.Row="0" Margin="0,0,0,16">
            <StackPanel>
                <TextBlock Text="Ghost Devices" FontSize="27" FontWeight="SemiBold" Foreground="#20242A"/>
                <TextBlock x:Name="SubtitleText" FontSize="14"
                           Foreground="#606873" Margin="0,5,0,0"/>
            </StackPanel>
            <Button x:Name="LanguageButton" HorizontalAlignment="Right" VerticalAlignment="Top"
                    MinWidth="92" Margin="0" Padding="12,7"/>
        </Grid>

        <DockPanel Grid.Row="1" Margin="0,0,0,12">
            <StackPanel Orientation="Horizontal" DockPanel.Dock="Left">
                <Button x:Name="ScanButton" Background="#2878D0" Foreground="White"/>
                <Button x:Name="SelectAllButton" IsEnabled="False"/>
                <Button x:Name="RemoveButton" IsEnabled="False"
                        Background="#C83C3C" Foreground="White"/>
            </StackPanel>
            <TextBlock x:Name="CountText" VerticalAlignment="Center"
                       HorizontalAlignment="Right" Foreground="#606873" FontSize="14"/>
        </DockPanel>

        <Border Grid.Row="2" Background="White" BorderBrush="#D9DEE5" BorderThickness="1"
                CornerRadius="5" Padding="8">
            <Grid>
                <TreeView x:Name="DeviceTree" BorderThickness="0" Background="Transparent"
                          ScrollViewer.HorizontalScrollBarVisibility="Disabled"
                          ScrollViewer.VerticalScrollBarVisibility="Auto"/>
                <TextBlock x:Name="EmptyText"
                           HorizontalAlignment="Center" VerticalAlignment="Center"
                           FontSize="17" Foreground="#8A929D"/>
            </Grid>
        </Border>

        <Grid Grid.Row="3" Margin="0,12,0,0">
            <TextBlock x:Name="StatusText" Foreground="#606873" VerticalAlignment="Center"
                       Margin="0,0,120,0" TextTrimming="CharacterEllipsis"/>
            <Button x:Name="ExitButton" HorizontalAlignment="Right" Margin="0"
                    MinWidth="100" Padding="18,8"/>
        </Grid>
    </Grid>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$subtitleText = $window.FindName('SubtitleText')
$languageButton = $window.FindName('LanguageButton')
$exitButton = $window.FindName('ExitButton')
$scanButton = $window.FindName('ScanButton')
$selectAllButton = $window.FindName('SelectAllButton')
$removeButton = $window.FindName('RemoveButton')
$deviceTree = $window.FindName('DeviceTree')
$emptyText = $window.FindName('EmptyText')
$countText = $window.FindName('CountText')
$statusText = $window.FindName('StatusText')

$script:deviceChecks = New-Object System.Collections.Generic.List[System.Windows.Controls.CheckBox]
$script:allSelected = $false
$script:isBusy = $false
$script:language = 'zh'
$script:hasScanned = $false

$classNamesZh = @{
    'Net'             = '網路介面卡'
    'Bluetooth'       = '藍牙'
    'USB'             = '通用序列匯流排控制器'
    'HIDClass'        = '人機介面裝置'
    'Keyboard'        = '鍵盤'
    'Mouse'           = '滑鼠及其他指標裝置'
    'Media'           = '音效、視訊及遊戲控制器'
    'AudioEndpoint'   = '音訊輸入與輸出'
    'Display'         = '顯示卡'
    'Monitor'         = '監視器'
    'DiskDrive'       = '磁碟機'
    'CDROM'           = 'DVD/CD-ROM 光碟機'
    'Printer'         = '印表機'
    'Ports'           = '連接埠 (COM 和 LPT)'
    'System'          = '系統裝置'
    'SoftwareDevice'  = '軟體裝置'
    'Volume'          = '儲存磁碟區'
    'VolumeSnapshot'  = '儲存磁碟區陰影複製'
    'Image'           = '影像裝置'
    'Camera'          = '相機'
    'Sensor'          = '感應器'
    'Biometric'       = '生物特徵辨識裝置'
}

$classNamesEn = @{
    'Net'             = 'Network adapters'
    'Bluetooth'       = 'Bluetooth'
    'USB'             = 'Universal Serial Bus controllers'
    'HIDClass'        = 'Human Interface Devices'
    'Keyboard'        = 'Keyboards'
    'Mouse'           = 'Mice and other pointing devices'
    'Media'           = 'Sound, video and game controllers'
    'AudioEndpoint'   = 'Audio inputs and outputs'
    'Display'         = 'Display adapters'
    'Monitor'         = 'Monitors'
    'DiskDrive'       = 'Disk drives'
    'CDROM'           = 'DVD/CD-ROM drives'
    'Printer'         = 'Printers'
    'Ports'           = 'Ports (COM & LPT)'
    'System'          = 'System devices'
    'SoftwareDevice'  = 'Software devices'
    'Volume'          = 'Storage volumes'
    'VolumeSnapshot'  = 'Storage volume shadow copies'
    'Image'           = 'Imaging devices'
    'Camera'          = 'Cameras'
    'Sensor'          = 'Sensors'
    'Biometric'       = 'Biometric devices'
}

$strings = @{
    'zh' = @{
        WindowTitle = 'Ghost Devices 隱形裝置清理工具'
        Subtitle = '掃描並移除目前未連接到電腦的隱形裝置'
        Language = 'English'
        Scan = '掃描裝置'
        SelectAll = '全選'
        ClearAll = '取消全選'
        Remove = '刪除已選項目'
        NotScanned = '尚未掃描'
        StartScan = '按「掃描裝置」開始'
        Ready = '就緒'
        Exit = '離開'
        OtherClass = '其他裝置'
        Unnamed = '(未命名裝置)'
        Scanning = '正在掃描隱形裝置…'
        NoneFound = '未找到隱形裝置'
        ZeroCount = '0 個隱形裝置'
        NoneStatus = '掃描完成，沒有需要清理的裝置。'
        Count = '共 {0} 個裝置，{1} 個類別'
        ScanDone = '掃描完成：找到 {0} 個隱形裝置。'
        ScanFailed = '掃描失敗'
        ListFailed = '無法取得裝置清單。'
        ScanError = "掃描裝置時發生錯誤：`n{0}"
        RemovingStart = '正在移除 0 / {0}…'
        Removing = '正在移除 {0} / {1}：{2}'
        Summary = "處理完成。`n成功：{0}`n失敗：{1}"
        FailedList = "`n`n無法移除：`n{0}"
    }
    'en' = @{
        WindowTitle = 'Ghost Devices - Device Cleanup'
        Subtitle = 'Scan and remove devices that are not currently connected'
        Language = '中文'
        Scan = 'Scan devices'
        SelectAll = 'Select all'
        ClearAll = 'Clear all'
        Remove = 'Remove selected'
        NotScanned = 'Not scanned'
        StartScan = 'Select “Scan devices” to begin'
        Ready = 'Ready'
        Exit = 'Exit'
        OtherClass = 'Other devices'
        Unnamed = '(Unnamed device)'
        Scanning = 'Scanning for non-present devices…'
        NoneFound = 'No non-present devices found'
        ZeroCount = '0 non-present devices'
        NoneStatus = 'Scan complete. No devices need to be cleaned up.'
        Count = '{0} devices in {1} categories'
        ScanDone = 'Scan complete: {0} non-present devices found.'
        ScanFailed = 'Scan failed'
        ListFailed = 'Unable to retrieve the device list.'
        ScanError = "An error occurred while scanning devices:`n{0}"
        RemovingStart = 'Removing 0 / {0}…'
        Removing = 'Removing {0} / {1}: {2}'
        Summary = "Processing complete.`nSucceeded: {0}`nFailed: {1}"
        FailedList = "`n`nCould not remove:`n{0}"
    }
}

function Get-Text([string]$key, [object[]]$arguments) {
    $value = $strings[$script:language][$key]
    if ($null -ne $arguments -and $arguments.Count -gt 0) {
        return ($value -f $arguments)
    }
    return $value
}

function Get-ClassDisplayName([string]$className) {
    if ([string]::IsNullOrWhiteSpace($className)) { return (Get-Text 'OtherClass') }
    $names = if ($script:language -eq 'zh') { $classNamesZh } else { $classNamesEn }
    if ($names.ContainsKey($className)) {
        return ('{0} ({1})' -f $names[$className], $className)
    }
    return $className
}

function Set-Busy([bool]$busy, [string]$message) {
    $script:isBusy = $busy
    $scanButton.IsEnabled = -not $busy
    $selectAllButton.IsEnabled = (-not $busy -and $script:deviceChecks.Count -gt 0)
    $removeButton.IsEnabled = (-not $busy -and $script:deviceChecks.Count -gt 0)
    $statusText.Text = $message
    $window.Cursor = if ($busy) { [Windows.Input.Cursors]::Wait } else { $null }
}

function Update-SelectionState {
    $selected = @($script:deviceChecks | Where-Object { $_.IsChecked -eq $true }).Count
    $total = $script:deviceChecks.Count
    $script:allSelected = ($total -gt 0 -and $selected -eq $total)
    $selectAllButton.Content = if ($script:allSelected) { Get-Text 'ClearAll' } else { Get-Text 'SelectAll' }
    $removeLabel = Get-Text 'Remove'
    $removeButton.Content = if ($selected -gt 0) { "$removeLabel ($selected)" } else { $removeLabel }
    $removeButton.IsEnabled = (-not $script:isBusy -and $selected -gt 0)
}

function Add-DeviceRow($parent, $device) {
    $check = New-Object System.Windows.Controls.CheckBox
    $check.Margin = '6,5,4,5'
    $check.Tag = $device

    $panel = New-Object System.Windows.Controls.StackPanel
    $name = if (-not [string]::IsNullOrWhiteSpace($device.FriendlyName)) {
        $device.FriendlyName
    } elseif (-not [string]::IsNullOrWhiteSpace($device.Name)) {
        $device.Name
    } else {
        Get-Text 'Unnamed'
    }

    $nameText = New-Object System.Windows.Controls.TextBlock
    $nameText.Text = $name
    $nameText.FontSize = 14
    $nameText.TextWrapping = 'Wrap'
    $idText = New-Object System.Windows.Controls.TextBlock
    $idText.Text = $device.InstanceId
    $idText.FontSize = 11
    $idText.Foreground = '#7A828D'
    $idText.Margin = '0,2,0,0'
    $idText.TextWrapping = 'Wrap'
    [void]$panel.Children.Add($nameText)
    [void]$panel.Children.Add($idText)
    $check.Content = $panel
    $check.Add_Checked({ Update-SelectionState })
    $check.Add_Unchecked({ Update-SelectionState })

    $item = New-Object System.Windows.Controls.TreeViewItem
    $item.Header = $check
    $item.HorizontalContentAlignment = 'Stretch'
    [void]$parent.Items.Add($item)
    $script:deviceChecks.Add($check)
}

function Invoke-Scan {
    $script:hasScanned = $true
    Set-Busy $true (Get-Text 'Scanning')
    $deviceTree.Items.Clear()
    $script:deviceChecks.Clear()
    $emptyText.Visibility = 'Collapsed'
    $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Background)

    try {
        $ghostDevices = @(Get-PnpDevice -ErrorAction Stop | Where-Object { $_.Present -eq $false })
        $groups = @($ghostDevices | Group-Object {
            if ([string]::IsNullOrWhiteSpace($_.Class)) { 'Other' } else { $_.Class }
        } | Sort-Object { Get-ClassDisplayName $_.Name })

        foreach ($group in $groups) {
            $groupItem = New-Object System.Windows.Controls.TreeViewItem
            $groupItem.Header = ('{0}  ({1})' -f (Get-ClassDisplayName $group.Name), $group.Count)
            $groupItem.FontWeight = 'SemiBold'
            $groupItem.IsExpanded = $true
            $groupItem.HorizontalContentAlignment = 'Stretch'
            foreach ($device in @($group.Group | Sort-Object FriendlyName, InstanceId)) {
                Add-DeviceRow $groupItem $device
            }
            [void]$deviceTree.Items.Add($groupItem)
        }

        # 掃描完成後預設選取所有找到的隱形裝置。
        foreach ($check in $script:deviceChecks) {
            $check.IsChecked = $true
        }

        if ($ghostDevices.Count -eq 0) {
            $emptyText.Text = Get-Text 'NoneFound'
            $emptyText.Visibility = 'Visible'
            $countText.Text = Get-Text 'ZeroCount'
            Set-Busy $false (Get-Text 'NoneStatus')
        } else {
            $countText.Text = Get-Text 'Count' @($ghostDevices.Count, $groups.Count)
            Set-Busy $false (Get-Text 'ScanDone' @($ghostDevices.Count))
        }
        Update-SelectionState
    }
    catch {
        $emptyText.Text = Get-Text 'ScanFailed'
        $emptyText.Visibility = 'Visible'
        $countText.Text = Get-Text 'ScanFailed'
        Set-Busy $false (Get-Text 'ListFailed')
        [Windows.MessageBox]::Show(
            (Get-Text 'ScanError' @($_.Exception.Message)),
            'Ghost Devices', 'OK', 'Error'
        ) | Out-Null
    }
}

$scanButton.Add_Click({ Invoke-Scan })

function Set-Language {
    $window.Title = Get-Text 'WindowTitle'
    $subtitleText.Text = Get-Text 'Subtitle'
    $languageButton.Content = Get-Text 'Language'
    $scanButton.Content = Get-Text 'Scan'
    $exitButton.Content = Get-Text 'Exit'

    if (-not $script:hasScanned) {
        $countText.Text = Get-Text 'NotScanned'
        $emptyText.Text = Get-Text 'StartScan'
        $statusText.Text = Get-Text 'Ready'
    }
    Update-SelectionState
}

$languageButton.Add_Click({
    $script:language = if ($script:language -eq 'zh') { 'en' } else { 'zh' }
    Set-Language
    if ($script:hasScanned) { Invoke-Scan }
})

$exitButton.Add_Click({ $window.Close() })

$selectAllButton.Add_Click({
    $newState = -not $script:allSelected
    foreach ($check in $script:deviceChecks) {
        $check.IsChecked = $newState
    }
    Update-SelectionState
})

$removeButton.Add_Click({
    $selectedChecks = @($script:deviceChecks | Where-Object { $_.IsChecked -eq $true })
    if ($selectedChecks.Count -eq 0) { return }

    Set-Busy $true (Get-Text 'RemovingStart' @($selectedChecks.Count))
    $success = 0
    $failedNames = New-Object System.Collections.Generic.List[string]

    foreach ($check in $selectedChecks) {
        $device = $check.Tag
        $displayName = if ($device.FriendlyName) { $device.FriendlyName } else { $device.InstanceId }
        $statusText.Text = Get-Text 'Removing' @(($success + $failedNames.Count + 1), $selectedChecks.Count, $displayName)
        $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Background)

        & "$env:windir\System32\pnputil.exe" /remove-device "$($device.InstanceId)" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $success++
        } else {
            $failedNames.Add($displayName)
        }
    }

    $summary = Get-Text 'Summary' @($success, $failedNames.Count)
    if ($failedNames.Count -gt 0) {
        $summary += Get-Text 'FailedList' @(($failedNames -join "`n"))
    }
    [Windows.MessageBox]::Show(
        $summary, 'Ghost Devices', 'OK',
        $(if ($failedNames.Count -gt 0) { 'Warning' } else { 'Information' })
    ) | Out-Null
    Invoke-Scan
})

Set-Language
$window.Add_ContentRendered({ $scanButton.Focus() })
[void]$window.ShowDialog()
