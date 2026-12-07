# Helper to execute desktop-interactive actions in Session >= 1 even when called from SSH (Session 0).

function Test-AIWPInteractiveSession {
    return ([System.Diagnostics.Process]::GetCurrentProcess().SessionId -gt 0)
}

function Invoke-AIWPInDesktopSession {
    param(
        [Parameter(Mandatory=$true)][string]$ScriptPath,
        [string[]]$Arguments = @(),
        [int]$TimeoutSeconds = 45
    )

    if (Test-AIWPInteractiveSession) {
        & $ScriptPath @Arguments
        return 0
    }

    $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $runId = [Guid]::NewGuid().ToString("N").Substring(0, 8)
    $taskName = "AIWallpaperRun_$runId"
    $logFile = Join-Path $Script:AIWP_ROOT ("session-run-$runId.log")
    $wrapper = Join-Path $Script:AIWP_ROOT ("session-run-$runId.ps1")

    $argTokens = ($Arguments | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ", "
    $escScript = $ScriptPath -replace "'", "''"
    $escLog = $logFile -replace "'", "''"

    $wrapperCode = @"
`$ErrorActionPreference = 'Continue'
`$OutputEncoding = [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
`$code = 0
`$text = ''
try {
    `$invArgs = @($argTokens)
    `$text = (& '$escScript' @invArgs 2>&1 | Out-String)
    if (`$LASTEXITCODE -and `$LASTEXITCODE -ne 0) { `$code = [int]`$LASTEXITCODE }
} catch {
    `$code = 1
    `$text = `$text + "`r`n" + `$_.Exception.ToString()
}
[System.IO.File]::WriteAllText('$escLog', "EXIT=`$code`r`n`$text", (New-Object System.Text.UTF8Encoding(`$false)))
"@
    [System.IO.File]::WriteAllText($wrapper, $wrapperCode, (New-Object System.Text.UTF8Encoding($true)))

    try {
        $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$wrapper`""
        $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
        Register-ScheduledTask -TaskName $taskName -Action $action -Principal $principal -Force | Out-Null
        Start-ScheduledTask -TaskName $taskName

        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        while ((Get-Date) -lt $deadline) {
            if (Test-Path $logFile) { break }
            Start-Sleep -Milliseconds 250
        }

        if (-not (Test-Path $logFile)) {
            Write-Error "Interactive desktop task timed out after ${TimeoutSeconds}s (is the user signed in to the desktop?)"
            return 1
        }
        $raw = [System.IO.File]::ReadAllText($logFile, (New-Object System.Text.UTF8Encoding($false)))
        $lines = $raw -split "`r?`n"
        $exitCode = 0
        if ($lines.Count -gt 0 -and $lines[0] -match '^EXIT=(-?\d+)$') {
            $exitCode = [int]$Matches[1]
            if ($lines.Count -gt 1) {
                $body = ($lines[1..($lines.Count - 1)] -join "`n").TrimEnd()
                if ($body) { Write-Output $body }
            }
        } else {
            Write-Output $raw
        }
        return $exitCode
    } finally {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
        Remove-Item -Path $wrapper, $logFile -Force -ErrorAction SilentlyContinue
    }
}
