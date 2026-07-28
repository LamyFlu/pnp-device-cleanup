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
        Title="Ghost Devices 隱形裝置清理工具"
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

        <StackPanel Grid.Row="0" Margin="0,0,0,16">
            <TextBlock Text="Ghost Devices" FontSize="27" FontWeight="SemiBold" Foreground="#20242A"/>
            <TextBlock Text="掃描並移除目前未連接到電腦的隱形裝置" FontSize="14"
                       Foreground="#606873" Margin="0,5,0,0"/>
        </StackPanel>

        <DockPanel Grid.Row="1" Margin="0,0,0,12">
            <StackPanel Orientation="Horizontal" DockPanel.Dock="Left">
                <Button x:Name="ScanButton" Content="掃描裝置" Background="#2878D0" Foreground="White"/>
                <Button x:Name="SelectAllButton" Content="全選" IsEnabled="False"/>
                <Button x:Name="RemoveButton" Content="刪除已選項目" IsEnabled="False"
                        Background="#C83C3C" Foreground="White"/>
            </StackPanel>
            <TextBlock x:Name="CountText" Text="尚未掃描" VerticalAlignment="Center"
                       HorizontalAlignment="Right" Foreground="#606873" FontSize="14"/>
        </DockPanel>

        <Border Grid.Row="2" Background="White" BorderBrush="#D9DEE5" BorderThickness="1"
                CornerRadius="5" Padding="8">
            <Grid>
                <TreeView x:Name="DeviceTree" BorderThickness="0" Background="Transparent"
                          ScrollViewer.HorizontalScrollBarVisibility="Disabled"
                          ScrollViewer.VerticalScrollBarVisibility="Auto"/>
                <TextBlock x:Name="EmptyText" Text="按「掃描裝置」開始"
                           HorizontalAlignment="Center" VerticalAlignment="Center"
                           FontSize="17" Foreground="#8A929D"/>
            </Grid>
        </Border>

        <Grid Grid.Row="3" Margin="0,12,0,0">
            <TextBlock x:Name="StatusText" Text="就緒" Foreground="#606873" VerticalAlignment="Center"/>
            <TextBlock Text="需要系統管理員權限" Foreground="#8A929D"
                       HorizontalAlignment="Right" VerticalAlignment="Center"/>
        </Grid>
    </Grid>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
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

$classNames = @{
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

function Get-ClassDisplayName([string]$className) {
    if ([string]::IsNullOrWhiteSpace($className)) { return '其他裝置' }
    if ($classNames.ContainsKey($className)) {
        return ('{0} ({1})' -f $classNames[$className], $className)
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
    $selectAllButton.Content = if ($script:allSelected) { '取消全選' } else { '全選' }
    $removeButton.Content = if ($selected -gt 0) { "刪除已選項目 ($selected)" } else { '刪除已選項目' }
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
        '(未命名裝置)'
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
    Set-Busy $true '正在掃描隱形裝置…'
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

        if ($ghostDevices.Count -eq 0) {
            $emptyText.Text = '未找到隱形裝置'
            $emptyText.Visibility = 'Visible'
            $countText.Text = '0 個隱形裝置'
            Set-Busy $false '掃描完成，沒有需要清理的裝置。'
        } else {
            $countText.Text = ('共 {0} 個裝置，{1} 個類別' -f $ghostDevices.Count, $groups.Count)
            Set-Busy $false ('掃描完成：找到 {0} 個隱形裝置。' -f $ghostDevices.Count)
        }
        Update-SelectionState
    }
    catch {
        $emptyText.Text = '掃描失敗'
        $emptyText.Visibility = 'Visible'
        $countText.Text = '掃描失敗'
        Set-Busy $false '無法取得裝置清單。'
        [Windows.MessageBox]::Show(
            "掃描裝置時發生錯誤：`n$($_.Exception.Message)",
            'Ghost Devices', 'OK', 'Error'
        ) | Out-Null
    }
}

$scanButton.Add_Click({ Invoke-Scan })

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

    Set-Busy $true ('正在移除 0 / {0}…' -f $selectedChecks.Count)
    $success = 0
    $failedNames = New-Object System.Collections.Generic.List[string]

    foreach ($check in $selectedChecks) {
        $device = $check.Tag
        $displayName = if ($device.FriendlyName) { $device.FriendlyName } else { $device.InstanceId }
        $statusText.Text = ('正在移除 {0} / {1}：{2}' -f ($success + $failedNames.Count + 1), $selectedChecks.Count, $displayName)
        $window.Dispatcher.Invoke([Action]{}, [Windows.Threading.DispatcherPriority]::Background)

        & "$env:windir\System32\pnputil.exe" /remove-device "$($device.InstanceId)" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) {
            $success++
        } else {
            $failedNames.Add($displayName)
        }
    }

    $summary = "處理完成。`n成功：$success`n失敗：$($failedNames.Count)"
    if ($failedNames.Count -gt 0) {
        $summary += "`n`n無法移除：`n" + ($failedNames -join "`n")
    }
    [Windows.MessageBox]::Show(
        $summary, 'Ghost Devices', 'OK',
        $(if ($failedNames.Count -gt 0) { 'Warning' } else { 'Information' })
    ) | Out-Null
    Invoke-Scan
})

$window.Add_ContentRendered({ $scanButton.Focus() })
[void]$window.ShowDialog()
