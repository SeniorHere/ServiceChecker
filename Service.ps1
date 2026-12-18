# =====================================================
#        W H I S P E R
# =====================================================

$ErrorActionPreference = "SilentlyContinue"

function Write-Banner {
    $banner = @"

. . . . . . . . . . . . . . . . . . . . . . . . . . .
.                                                   .
.   __        ___     _                            .
.   \ \      / / |__ (_)___ _ __   ___ _ __         .
.    \ \ /\ / /| '_ \| / __| '_ \ / _ \ '__|        .
.     \ V  V / | | | | \__ \ |_) |  __/ |           .
.      \_/\_/  |_| |_|_|___/ .__/ \___|_|           .
.                           |_|                     .
.                                                   .
.               By Senior                          .
.               @senior.dll                        .
.                                                   .
. . . . . . . . . . . . . . . . . . . . . . . . . . .

   discord.gg/sRC7tphhMH

"@
    Write-Host $banner -ForegroundColor Cyan
}

function Get-BootTime {
    (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
}

function Show-ServiceStatus {
    Write-Host "----- SERVICES -----" -ForegroundColor White

    $services = @(
        @{ Name = "SysMain";       Label = "SysMain (Prefetch)" },
        @{ Name = "bam";           Label = "BAM" },
        @{ Name = "EventLog";      Label = "Event Log" },
        @{ Name = "EventSystem";   Label = "COM+ Event System" },
        @{ Name = "WSearch";       Label = "Windows Search" },
        @{ Name = "DPS";           Label = "Diagnostic Policy Service" },
        @{ Name = "DiagTrack";     Label = "Diagnostics Tracking Service" },
        @{ Name = "PcaSvc";        Label = "Program Compatibility Assistant" },
        @{ Name = "Schedule";      Label = "Task Scheduler" },
        @{ Name = "Winmgmt";       Label = "WMI" },
        @{ Name = "WdNisSvc";      Label = "Defender Network Inspection" },
        @{ Name = "WinDefend";     Label = "Windows Defender" },
        @{ Name = "SENS";         Label = "System Event Notification" },
        @{ Name = "ProfSvc";       Label = "User Profile Service" }
    )

    foreach ($svc in $services) {
        $s = Get-Service -Name $svc.Name -ErrorAction SilentlyContinue
        if (-not $s) {
            Write-Host ("  [{0}] NOT FOUND" -f $svc.Label) -ForegroundColor DarkGray
            continue
        }

        if ($s.Status -eq "Running") {
            Write-Host ("  [{0}] RUNNING" -f $svc.Label) -ForegroundColor Green
        } else {
            Write-Host ("  [{0}] {1}" -f $svc.Label, $s.Status.ToString().ToUpper()) -ForegroundColor Red
        }
    }
    Write-Host ""
}

function Show-BootInfo {
    Write-Host "----- BOOT INFO -----" -ForegroundColor White
    $boot = Get-BootTime
    $uptime = (Get-Date) - $boot
    Write-Host ("  Last boot time : {0}" -f $boot) -ForegroundColor Yellow
    Write-Host ("  Uptime         : {0}d {1}h {2}m" -f $uptime.Days, $uptime.Hours, $uptime.Minutes) -ForegroundColor Yellow
    Write-Host ""
}

function Show-PrefetchAnalysis {
    Write-Host "----- PREFETCH -----" -ForegroundColor White
    $path = "C:\Windows\Prefetch"
    $boot = Get-BootTime

    if (-not (Test-Path $path)) {
        Write-Host "  Prefetch folder not found (SysMain likely disabled)." -ForegroundColor Red
        Write-Host ""
        return
    }

    $files = Get-ChildItem -Path $path -Filter "*.pf" -ErrorAction SilentlyContinue
    if (-not $files) {
        Write-Host "  No .pf files found." -ForegroundColor Red
        Write-Host ""
        return
    }

    Write-Host ("  Total .pf files : {0}" -f $files.Count) -ForegroundColor Yellow

    # Entries created/modified since last boot (what ran this session)
    $sinceBoot = $files | Where-Object { $_.LastWriteTime -gt $boot } | Sort-Object LastWriteTime -Descending

    Write-Host ("  Entries since boot : {0}" -f $sinceBoot.Count) -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  Most recent executions this session:" -ForegroundColor White

    $sinceBoot | Select-Object -First 15 | ForEach-Object {
        $name = $_.BaseName -replace '-[0-9A-F]{8}$', ''
        Write-Host ("    [{0}] {1}" -f $_.LastWriteTime, $name) -ForegroundColor Green
    }

    # Flag suspicious / interesting process prefetch (java, cmd, python, rundll32, regsvr32)
    $watchList = @("JAVAW", "JAVA", "CMD", "PYTHON", "PYTHONW", "PY", "RUNDLL32", "REGSVR32", "POWERSHELL")
    $hits = $sinceBoot | Where-Object {
        $base = $_.BaseName.ToUpper()
        $watchList | Where-Object { $base.StartsWith($_ + "-") -or $base -eq $_ }
    }

    if ($hits) {
        Write-Host ""
        Write-Host "  Watchlist process prefetch found:" -ForegroundColor Red
        $hits | ForEach-Object {
            Write-Host ("    [{0}] {1}" -f $_.LastWriteTime, $_.Name) -ForegroundColor Red
        }
    }
    Write-Host ""
}

function Show-JournalClearTime {
    Write-Host "----- USN JOURNAL -----" -ForegroundColor White
    try {
        $journalInfo = fsutil usn queryjournal C: 2>$null
        if (-not $journalInfo) {
            Write-Host "  Could not query USN journal (admin rights required)." -ForegroundColor DarkGray
            Write-Host ""
            return
        }

        $createLine = $journalInfo | Where-Object { $_ -match "^(Journal ID|Creation Time)" }
        foreach ($line in $createLine) {
            Write-Host ("  {0}" -f $line.Trim()) -ForegroundColor Yellow
        }

        # Event ID 102 in NTFS log = journal deleted, if present
        $delEvents = Get-WinEvent -FilterHashtable @{ LogName = 'System' } -ErrorAction SilentlyContinue |
                     Where-Object { $_.Message -match "USN journal" -and $_.Message -match "delet" }

        $boot = Get-BootTime
        if ($delEvents) {
            foreach ($ev in $delEvents) {
                $line = "  [{0}] USN journal deletion event" -f $ev.TimeCreated
                if ($ev.TimeCreated -gt $boot) {
                    Write-Host $line -ForegroundColor Red
                } else {
                    Write-Host $line -ForegroundColor Green
                }
            }
        } else {
            Write-Host "  No journal deletion events found." -ForegroundColor Green
        }
    } catch {
        Write-Host "  Could not read journal info." -ForegroundColor DarkGray
    }
    Write-Host ""
}

function Show-FileInfoDriver {
    Write-Host "----- FILEINFO DRIVER -----" -ForegroundColor White
    $drv = Get-CimInstance Win32_SystemDriver -Filter "Name='FileInfo'"
    if ($drv -and $drv.State -eq "Running") {
        Write-Host "  [FileInfo.sys] LOADED" -ForegroundColor Green
    } else {
        Write-Host "  [FileInfo.sys] NOT LOADED / UNLOADED" -ForegroundColor Red
    }
    Write-Host ""
}

function Show-PrefetchFolderACL {
    Write-Host "----- PREFETCH FOLDER PERMISSIONS -----" -ForegroundColor White
    $path = "C:\Windows\Prefetch"
    try {
        $acl = Get-Acl $path
        $denyRules = $acl.Access | Where-Object { $_.AccessControlType -eq "Deny" -and $_.IdentityReference -match "SYSTEM" }
        if ($denyRules) {
            Write-Host "  [ACL] SYSTEM has DENY rules on Prefetch folder" -ForegroundColor Red
            foreach ($r in $denyRules) {
                Write-Host ("    -> {0} : {1}" -f $r.IdentityReference, $r.FileSystemRights) -ForegroundColor Red
            }
        } else {
            Write-Host "  [ACL] No SYSTEM deny rules found" -ForegroundColor Green
        }
    } catch {
        Write-Host "  [ACL] Could not read permissions" -ForegroundColor DarkGray
    }
    Write-Host ""
}

function Show-EventLogActivity {
    Write-Host "----- EVENT LOG CLEAR CHECK -----" -ForegroundColor White

    $boot = Get-BootTime
    Write-Host ("  Boot time: {0}" -f $boot) -ForegroundColor Yellow

    # Event ID 1102 = The audit log was cleared
    # Event ID 104  = The System log file was cleared
    $clearEvents = Get-WinEvent -FilterHashtable @{ LogName = 'Security','System'; Id = 1102,104 } -ErrorAction SilentlyContinue

    if (-not $clearEvents) {
        Write-Host "  No log-clear events found." -ForegroundColor Green
        Write-Host ""
        return
    }

    foreach ($ev in $clearEvents) {
        $line = "  [{0}] Log cleared  (Event ID {1})" -f $ev.TimeCreated, $ev.Id
        if ($ev.TimeCreated -gt $boot) {
            Write-Host $line -ForegroundColor Red
        } else {
            Write-Host $line -ForegroundColor Green
        }
    }
    Write-Host ""
}

function Show-FileInfoUnloadEvent {
    Write-Host "----- FILEINFO UNLOAD EVENT -----" -ForegroundColor White
    $boot = Get-BootTime
    $events = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1 } -ErrorAction SilentlyContinue |
              Where-Object { $_.Message -match "FileInfo" -and $_.Message -match "unloaded" }

    if (-not $events) {
        Write-Host "  No FileInfo unload events found." -ForegroundColor Green
        Write-Host ""
        return
    }

    foreach ($ev in $events) {
        $line = "  [{0}] FileInfo unload event" -f $ev.TimeCreated
        if ($ev.TimeCreated -gt $boot) {
            Write-Host $line -ForegroundColor Red
        } else {
            Write-Host $line -ForegroundColor Green
        }
    }
    Write-Host ""
}

# ================= MAIN =================
Clear-Host
Write-Banner
Show-BootInfo
Show-ServiceStatus
Show-PrefetchAnalysis
Show-FileInfoDriver
Show-PrefetchFolderACL
Show-EventLogActivity
Show-FileInfoUnloadEvent
Show-JournalClearTime

Write-Host "----- DONE -----" -ForegroundColor Cyan
Write-Host "discord.gg/sRC7tphhMH" -ForegroundColor DarkCyan
Write-Host ""
