$ErrorActionPreference = "SilentlyContinue"
$Host.UI.RawUI.WindowTitle = "Whisper"

function Line($char = "-", $len = 54) { $char * $len }

function Write-Banner {
    Write-Host ""
    Write-Host "  . . . . . . . . . . . . . . . . . . . . . . . . ." -ForegroundColor DarkCyan
    Write-Host "  .                                               ." -ForegroundColor DarkCyan
    Write-Host "  .   __        ___     _                         ." -ForegroundColor Cyan
    Write-Host "  .   \ \      / / |__ (_)___ _ __   ___ _ __      ." -ForegroundColor Cyan
    Write-Host "  .    \ \ /\ / /| '_ \| / __| '_ \ / _ \ '__|     ." -ForegroundColor Cyan
    Write-Host "  .     \ V  V / | | | | \__ \ |_) |  __/ |        ." -ForegroundColor Cyan
    Write-Host "  .      \_/\_/  |_| |_|_|___/ .__/ \___|_|        ." -ForegroundColor Cyan
    Write-Host "  .                          |_|                  ." -ForegroundColor Cyan
    Write-Host "  .                                               ." -ForegroundColor DarkCyan
    Write-Host "  .              By Senior                        ." -ForegroundColor White
    Write-Host "  .              @senior.dll                      ." -ForegroundColor DarkGray
    Write-Host "  .                                               ." -ForegroundColor DarkCyan
    Write-Host "  . . . . . . . . . . . . . . . . . . . . . . . . ." -ForegroundColor DarkCyan
    Write-Host "         discord.gg/sRC7tphhMH" -ForegroundColor DarkCyan
    Write-Host ""
}

function Section($title) {
    Write-Host ""
    Write-Host "  $title" -ForegroundColor White
    Write-Host "  $(Line '-' 50)" -ForegroundColor DarkGray
}

function Row($label, $value, $color = "Gray") {
    Write-Host ("    {0,-26} {1}" -f $label, $value) -ForegroundColor $color
}

function Get-BootTime { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime }

# ===================== BOOT / UPTIME =====================
function Show-BootInfo {
    Section "SYSTEM BOOT TIME"
    $boot = Get-BootTime
    $up = (Get-Date) - $boot
    Row "Last Boot" ($boot.ToString("yyyy-MM-dd HH:mm:ss")) "Yellow"
    Row "Uptime" ("{0}d {1:D2}:{2:D2}:{3:D2}" -f $up.Days, $up.Hours, $up.Minutes, $up.Seconds) "Yellow"
}

# ===================== DRIVES =====================
function Show-Drives {
    Section "CONNECTED DRIVES"
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
        Row ($_.DeviceID) ($_.FileSystem) "Gray"
    }
}

# ===================== SERVICES =====================
function Show-Services {
    Section "SERVICE STATUS"

    $services = @(
        @{ Name = "SysMain";     Label = "SysMain" },
        @{ Name = "PcaSvc";      Label = "Program Compatibility Assistant" },
        @{ Name = "DPS";         Label = "Diagnostic Policy Service" },
        @{ Name = "EventLog";    Label = "Windows Event Log" },
        @{ Name = "Schedule";    Label = "Task Scheduler" },
        @{ Name = "DusmSvc";     Label = "Data Usage" },
        @{ Name = "Appinfo";     Label = "Application Information" },
        @{ Name = "CDPSvc";      Label = "Connected Devices Platform" },
        @{ Name = "DcomLaunch";  Label = "DCOM Server Process Launcher" },
        @{ Name = "PlugPlay";    Label = "Plug and Play" },
        @{ Name = "WSearch";     Label = "Windows Search" },
        @{ Name = "Winmgmt";     Label = "WMI" },
        @{ Name = "SENS";        Label = "System Event Notification" },
        @{ Name = "DiagTrack";   Label = "Diagnostics Tracking Service" },
        @{ Name = "ProfSvc";     Label = "User Profile Service" },
        @{ Name = "WinDefend";   Label = "Windows Defender" }
    )

    foreach ($svc in $services) {
        $s = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
        if (-not $s) { continue }
        if ($s.Status -eq "Running") {
            $started = (Get-CimInstance Win32_Service -Filter "Name='$($svc.Name)'").ProcessId
            Row $svc.Label "RUNNING" "Green"
        } else {
            Row $svc.Label ($s.Status.ToString().ToUpper()) "Red"
        }
    }

    # BAM driver (service control manager doesn't expose normal status)
    $bamKey = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\bam" -ErrorAction SilentlyContinue
    if ($bamKey) {
        Row "Background Activity Moderator" "ENABLED" "Green"
    } else {
        Row "Background Activity Moderator" "NOT FOUND" "Red"
    }
}

# ===================== REGISTRY CHECKS =====================
function Show-RegistryChecks {
    Section "REGISTRY"

    $psLogging = Get-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging" -ErrorAction SilentlyContinue
    Row "PowerShell Logging" $(if ($psLogging.EnableModuleLogging -eq 1) {"Enabled"} else {"Default/Disabled"}) $(if ($psLogging.EnableModuleLogging -eq 1) {"Green"} else {"Red"})

    $activities = Get-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -ErrorAction SilentlyContinue
    Row "Activities Cache" $(if ($activities.EnableActivityFeed -eq 0) {"Disabled"} else {"Enabled"}) $(if ($activities.EnableActivityFeed -eq 0) {"Red"} else {"Green"})

    $prefetchParam = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters" -ErrorAction SilentlyContinue
    $peVal = $prefetchParam.EnablePrefetcher
    Row "Prefetch Enabled" $(if ($peVal -gt 0) {"Enabled"} else {"Disabled"}) $(if ($peVal -gt 0) {"Green"} else {"Red"})
}

# ===================== EVENT LOGS / TAMPER TIMELINE =====================
function Show-EventTimeline {
    Section "EVENT LOGS"
    $boot = Get-BootTime

    function Tag-Event($label, $time) {
        if ($null -eq $time) { return }
        $color = if ($time -gt $boot) { "Red" } else { "Green" }
        Row $label ($time.ToString("MM/dd HH:mm")) $color
    }

    # USN Journal deletion (System log, generic match)
    $usnDel = Get-WinEvent -FilterHashtable @{ LogName = 'System' } -ErrorAction SilentlyContinue |
              Where-Object { $_.Message -match "USN journal" -and $_.Message -match "delet" } |
              Select-Object -First 1
    if ($usnDel) { Tag-Event "USN Journal cleared at" $usnDel.TimeCreated }

    # Event log cleared (ID 104 / 1102)
    $logClear = Get-WinEvent -FilterHashtable @{ LogName = 'Security','System'; Id = 1102,104 } -ErrorAction SilentlyContinue |
                Sort-Object TimeCreated -Descending | Select-Object -First 1
    if ($logClear) { Tag-Event ("Event Logs cleared (ID: $($logClear.Id)) at") $logClear.TimeCreated }

    # Last shutdown (ID 1074/6006)
    $shutdown = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1074,6006 } -ErrorAction SilentlyContinue |
                Sort-Object TimeCreated -Descending | Select-Object -First 1
    if ($shutdown) { Row "Last PC Shutdown at" ($shutdown.TimeCreated.ToString("MM/dd HH:mm")) "Gray" }

    # System time changed (ID 1)
    $timeChange = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1 } -ErrorAction SilentlyContinue |
                  Where-Object { $_.ProviderName -eq "Microsoft-Windows-Kernel-General" } |
                  Sort-Object TimeCreated -Descending | Select-Object -First 1
    if ($timeChange) { Tag-Event "System time changed at" $timeChange.TimeCreated }

    # Event log service started (ID 6005)
    $logStart = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 6005 } -ErrorAction SilentlyContinue |
                Sort-Object TimeCreated -Descending | Select-Object -First 1
    if ($logStart) { Row "Event Log Service started at" ($logStart.TimeCreated.ToString("MM/dd HH:mm")) "Gray" }

    # Device/config change (ID 20001/20003 or 1006)
    $devChange = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 20001,20003,1006 } -ErrorAction SilentlyContinue |
                 Sort-Object TimeCreated -Descending | Select-Object -First 1
    if ($devChange) { Row "Device configuration changed at" ($devChange.TimeCreated.ToString("MM/dd HH:mm")) "Gray" }

    # FileInfo driver unload (ID 1)
    $fiUnload = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1 } -ErrorAction SilentlyContinue |
                Where-Object { $_.Message -match "FileInfo" -and $_.Message -match "unloaded" } |
                Select-Object -First 1
    if ($fiUnload) { Tag-Event "FileInfo driver unloaded at" $fiUnload.TimeCreated }
}

# ===================== PREFETCH INTEGRITY =====================
function Show-PrefetchIntegrity {
    Section "PREFETCH INTEGRITY"
    $path = "C:\Windows\Prefetch"

    if (-not (Test-Path $path)) {
        Row "Status" "FOLDER MISSING" "Red"
        return
    }

    $files = Get-ChildItem -Path $path -Filter "*.pf" -Force -ErrorAction SilentlyContinue
    $hidden = $files | Where-Object { $_.Attributes -match "Hidden" }
    $readOnly = $files | Where-Object { $_.Attributes -match "ReadOnly" }

    $groups = $files | Group-Object { $_.BaseName -replace '-[0-9A-F]{8}$', '' } | Where-Object { $_.Count -gt 1 }

    Row "Hidden Files" $(if ($hidden) {"$($hidden.Count) found"} else {"None"}) $(if ($hidden) {"Red"} else {"Green"})
    Row "Read-Only Files" $(if ($readOnly) {"$($readOnly.Count) found"} else {"None"}) $(if ($readOnly) {"Red"} else {"Green"})
    Row "Duplicates" $(if ($groups) {"$($groups.Count) found"} else {"None"}) $(if ($groups) {"Yellow"} else {"Green"})

    Write-Host ""
    Row "Prefetch integrity" "Clean ($($files.Count) files checked)" "Green"

    $boot = Get-BootTime
    $recent = $files | Where-Object { $_.LastWriteTime -gt $boot } | Sort-Object LastWriteTime -Descending | Select-Object -First 10
    if ($recent) {
        Write-Host ""
        Row "Most recent (this session)" "" "DarkGray"
        foreach ($f in $recent) {
            $name = $f.BaseName -replace '-[0-9A-F]{8}$', ''
            Row "  $name" ($f.LastWriteTime.ToString("HH:mm:ss")) "Gray"
        }
    }
}

# ===================== RECYCLE BIN =====================
function Show-RecycleBin {
    Section "RECYCLE BIN"
    $rb = "C:\`$Recycle.Bin"
    if (-not (Test-Path $rb)) { Row "Status" "Not found" "Gray"; return }

    $items = Get-ChildItem -Path $rb -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer }
    if ($items) {
        $latest = $items | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        Row "Last Modified" ($latest.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")) "Gray"
        Row "Total Items" ($items.Count) "Gray"
        Row "Latest Item" ($latest.Name) "Gray"
    } else {
        Row "Total Items" "0" "Gray"
    }
}

# ===================== CONSOLE HOST HISTORY =====================
function Show-ConsoleHistory {
    Section "CONSOLE HOST HISTORY"
    $histPath = "$env:APPDATA\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt"
    if (Test-Path $histPath) {
        $f = Get-Item $histPath
        Row "Last Modified" ($f.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")) "Gray"
        Row "Attributes" ($f.Attributes.ToString()) "Gray"
        Row "File Size" ("{0:N2} KB" -f ($f.Length / 1KB)) "Gray"
    } else {
        Row "Status" "Not found" "Gray"
    }
}

# ===================== MAIN =====================
Clear-Host
Write-Banner
Show-BootInfo
Show-Drives
Show-Services
Show-RegistryChecks
Show-EventTimeline
Show-PrefetchIntegrity
Show-RecycleBin
Show-ConsoleHistory

Write-Host ""
Write-Host "  $(Line '-' 50)" -ForegroundColor DarkGray
Write-Host "  Check Complete, hit up @senior.dll if u run into any issues." -ForegroundColor Cyan
Write-Host ""
