# NetzSchalter - Netzwerk per Klick im Infobereich aus- und einschalten

# Ohne Adminrechte neu starten (Adapter schalten braucht Elevation)
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
if (-not $admin -and $PSCommandPath) {
    Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Merkt sich die selbst deaktivierten Adapter (auch ueber Neustarts)
$stateFile = Join-Path $env:LOCALAPPDATA 'NetzSchalter.txt'

function New-RoundIcon([System.Drawing.Color]$color) {
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $color), 1, 1, 30, 30)
    $g.DrawEllipse((New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 2), 2, 2, 27, 27)
    # Power-Symbol
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 3
    $g.DrawArc($pen, 9, 9, 14, 14, -55, 290)
    $g.DrawLine($pen, 16, 6, 16, 15)
    $g.Dispose()
    [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

$iconOn  = New-RoundIcon ([System.Drawing.Color]::FromArgb(34, 177, 76))
$iconOff = New-RoundIcon ([System.Drawing.Color]::FromArgb(220, 40, 40))

function Get-ActiveAdapters { @(Get-NetAdapter -Physical | Where-Object Status -ne 'Disabled') }

$tray = New-Object System.Windows.Forms.NotifyIcon

function Update-Icon {
    if ((Get-ActiveAdapters).Count -gt 0) {
        $tray.Icon = $iconOn;  $tray.Text = 'Netzwerk AN - Klick zum Ausschalten'
    } else {
        $tray.Icon = $iconOff; $tray.Text = 'Netzwerk AUS - Klick zum Einschalten'
    }
}

function Switch-Network {
    try {
        $active = Get-ActiveAdapters
        if ($active.Count -gt 0) {
            if ([System.Windows.Forms.SystemInformation]::TerminalServerSession) {
                $answer = [System.Windows.Forms.MessageBox]::Show('Du bist per RDP verbunden. Die Verbindung geht verloren. Trotzdem ausschalten?', 'NetzSchalter', 'YesNo', 'Warning')
                if ($answer -ne 'Yes') { return }
            }
            $active.Name | Set-Content $stateFile -Encoding UTF8
            $active | Disable-NetAdapter -Confirm:$false -ErrorAction Stop
        } else {
            $names = if (Test-Path $stateFile) { Get-Content $stateFile -Encoding UTF8 }
            $all = Get-NetAdapter -Physical
            $targets = @($all | Where-Object Name -in $names)
            if ($targets.Count -eq 0) { $targets = $all }
            $targets | Enable-NetAdapter -Confirm:$false -ErrorAction Stop
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show("Fehler: $($_.Exception.Message)", 'NetzSchalter') | Out-Null
    }
    Update-Icon
}

$tray.add_MouseClick({ if ($_.Button -eq 'Left') { Switch-Network } })

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Items.Add('Beenden').add_Click({ $tray.Visible = $false; [System.Windows.Forms.Application]::Exit() })
$tray.ContextMenuStrip = $menu

# Status auch bei Aenderungen von aussen aktuell halten
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 3000
$timer.add_Tick({ Update-Icon })
$timer.Start()

Update-Icon
$tray.Visible = $true
[System.Windows.Forms.Application]::Run()
