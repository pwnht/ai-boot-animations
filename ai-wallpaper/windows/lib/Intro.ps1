# Fullscreen unlock intro animation + voice/SFX + ducked BGM player and zero-flash SessionWatcher daemon manager.

function Find-AIWPUnlockDaemonExe {
    $exe = Join-Path $Script:AIWP_ROOT "daemon\AIWallpaperUnlockDaemon.exe"
    if (Test-Path $exe) { return $exe }
    return $null
}

function Invoke-AIWPIntroAnimation {
    param(
        [Parameter(Mandatory=$true)]$Theme,
        [int]$Volume = 80,
        [bool]$BgmEnabled = $true,
        [int]$BgmVolume = 85,
        [int]$DelayMs = 0
    )

    if (-not (Test-Path $Theme.Intro)) {
        throw "Intro video not found: $($Theme.Intro)"
    }
    $daemonExe = Find-AIWPUnlockDaemonExe
    if (-not $daemonExe) {
        throw "AIWallpaperUnlockDaemon.exe not found."
    }

    $existing = Get-CimInstance Win32_Process -Filter "Name='mpv.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like "*AIWallpaperIntro*" }
    if ($existing) { return "already_playing" }

    if ($DelayMs -gt 0) { Start-Sleep -Milliseconds $DelayMs }

    # Single source of truth: reuse daemon's embedded --wid + non-flip D3D11 player (zero NVIDIA Overlay!)
    Start-Process -FilePath $daemonExe -ArgumentList "--play-now $($Theme.Id)"
    return "started"
}

function Sync-AIWPUnlockTrigger {
    param([Parameter(Mandatory=$true)][bool]$Enabled)

    $runKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
    $runName = "AIWallpaperUnlockDaemon"
    $taskName = "AIWallpaperUnlockDaemon"
    $daemonExe = Find-AIWPUnlockDaemonExe

    # Clean up legacy task names if present
    foreach ($legacy in @("AIWallpaperUnlockIntro", "AIWPTestLively")) {
        try {
            $oldTask = Get-ScheduledTask -TaskName $legacy -ErrorAction SilentlyContinue
            if ($oldTask) {
                Unregister-ScheduledTask -TaskName $legacy -Confirm:$false -ErrorAction SilentlyContinue
            }
        } catch {}
    }

    if (-not $Enabled) {
        Remove-ItemProperty -Path $runKey -Name $runName -ErrorAction SilentlyContinue
        try {
            $t = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            if ($t) { Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue }
        } catch {}
        Get-Process -Name "AIWallpaperUnlockDaemon" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        return "disabled"
    }

    if (-not $daemonExe) {
        return "missing-daemon"
    }

    # Prefer Task Scheduler AtLogOn (fires immediately at Winlogon 7001, bypassing Explorer's ~28s Run-key delay).
    $taskConfigured = $false
    try {
        $existingTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        $needsUpdate = $true
        if ($existingTask -and $existingTask.Actions.Count -gt 0) {
            $act = $existingTask.Actions[0]
            if ($act.Execute -eq $daemonExe -and $act.Arguments -eq "--on-logon" -and $existingTask.State -ne "Disabled") {
                $needsUpdate = $false
                $taskConfigured = $true
            }
        }
        if ($needsUpdate) {
            $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $action = New-ScheduledTaskAction -Execute $daemonExe -Argument "--on-logon"
            $trigger = New-ScheduledTaskTrigger -AtLogOn -User $sid
            $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
            $settings = New-ScheduledTaskSettingsSet `
                -AllowStartIfOnBatteries `
                -DontStopIfGoingOnBatteries `
                -ExecutionTimeLimit ([TimeSpan]::Zero) `
                -MultipleInstances IgnoreNew `
                -StartWhenAvailable
            Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
            $taskConfigured = $true
        }
    } catch {
        $taskConfigured = $false
    }

    if ($taskConfigured) {
        # Single source of truth: remove slow HKCU\Run entry once Logon Scheduled Task is active
        Remove-ItemProperty -Path $runKey -Name $runName -ErrorAction SilentlyContinue
    } else {
        # Non-elevated fallback if scheduled task could not be created
        Set-ItemProperty -Path $runKey -Name $runName -Value "`"$daemonExe`" --on-logon"
    }

    Get-Process -Name "AIWallpaperUnlockDaemon" -ErrorAction SilentlyContinue |
        Where-Object { $_.SessionId -eq 0 } | Stop-Process -Force -ErrorAction SilentlyContinue

    $running = Get-Process -Name "AIWallpaperUnlockDaemon" -ErrorAction SilentlyContinue |
        Where-Object { $_.SessionId -gt 0 }
    if (-not $running) {
        if (Test-AIWPInteractiveSession) {
            Start-Process -FilePath $daemonExe
        } else {
            $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $tn = "AIWPStartDaemon_" + ([Guid]::NewGuid().ToString("N").Substring(0, 6))
            try {
                $action = New-ScheduledTaskAction -Execute $daemonExe
                $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
                Register-ScheduledTask -TaskName $tn -Action $action -Principal $principal -Force | Out-Null
                Start-ScheduledTask -TaskName $tn
                Start-Sleep -Milliseconds 700
            } finally {
                Unregister-ScheduledTask -TaskName $tn -Confirm:$false -ErrorAction SilentlyContinue
            }
        }
    }

    $proc = Get-Process -Name "AIWallpaperUnlockDaemon" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -gt 0 }
    if ($proc) {
        return "running (PID=$($proc.Id -join ','))"
    }
    return "registered"
}
