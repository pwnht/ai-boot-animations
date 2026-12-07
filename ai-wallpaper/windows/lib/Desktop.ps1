# Windows desktop wallpaper controller: static Win32 wallpaper + Lively Wallpaper live video layer.

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AIWPWin32Desktop {
    public const int SPI_SETDESKWALLPAPER = 0x0014;
    public const int SPIF_UPDATEINIFILE = 0x01;
    public const int SPIF_SENDWININICHANGE = 0x02;
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@ -ErrorAction SilentlyContinue

function Find-AIWPLivelyExe {
    foreach ($cand in @(
        (Join-Path $env:LOCALAPPDATA "Programs\Lively Wallpaper\Lively.exe"),
        "C:\Program Files\Lively Wallpaper\Lively.exe",
        "C:\Program Files (x86)\Lively Wallpaper\Lively.exe"
    )) {
        if (Test-Path $cand) { return $cand }
    }
    return $null
}

function Set-AIWPStaticDesktopWallpaper {
    param([Parameter(Mandatory=$true)][string]$ImagePath)

    if (-not (Test-Path $ImagePath)) {
        throw "Desktop wallpaper image not found: $ImagePath"
    }
    $deskKey = "HKCU:\Control Panel\Desktop"
    Set-ItemProperty -Path $deskKey -Name "WallpaperStyle" -Value "10"
    Set-ItemProperty -Path $deskKey -Name "TileWallpaper" -Value "0"
    $ok = [AIWPWin32Desktop]::SystemParametersInfo(
        [AIWPWin32Desktop]::SPI_SETDESKWALLPAPER,
        0,
        $ImagePath,
        [AIWPWin32Desktop]::SPIF_UPDATEINIFILE -bor [AIWPWin32Desktop]::SPIF_SENDWININICHANGE
    )
    if (-not $ok) {
        Write-Warning "SystemParametersInfo(SPI_SETDESKWALLPAPER) returned false (err=$([Runtime.InteropServices.Marshal]::GetLastWin32Error()))"
    }
}

function Register-AIWPLivelyLibraryThemes {
    $libRoot = Join-Path $env:LOCALAPPDATA "Lively Wallpaper\Library\wallpapers"
    New-Item -ItemType Directory -Force -Path $libRoot | Out-Null

    foreach ($t in (Get-AIWPThemes)) {
        $entryDir = Join-Path $libRoot ("aiwp-" + $t.Id)
        New-Item -ItemType Directory -Force -Path $entryDir | Out-Null

        $vidDst = Join-Path $entryDir "loop.mp4"
        if (-not (Test-Path $vidDst) -and (Test-Path $t.Video)) {
            try {
                New-Item -ItemType HardLink -Path $vidDst -Target $t.Video -Force | Out-Null
            } catch {
                Copy-Item -Path $t.Video -Destination $vidDst -Force
            }
        }

        $thumbSrc = Join-Path $t.Dir "frame.png"
        if (-not (Test-Path $thumbSrc)) { $thumbSrc = $t.Frame }
        $thumbDst = Join-Path $entryDir "thumbnail.png"
        if (-not (Test-Path $thumbDst) -and (Test-Path $thumbSrc)) {
            try {
                New-Item -ItemType HardLink -Path $thumbDst -Target $thumbSrc -Force | Out-Null
            } catch {
                Copy-Item -Path $thumbSrc -Destination $thumbDst -Force
            }
        }

        $infoPath = Join-Path $entryDir "LivelyInfo.json"
        $info = [ordered]@{
            AppVersion     = "2.2.1.0"
            Title          = "AI · $($t.Label)"
            Thumbnail      = "thumbnail.png"
            Preview        = $null
            Desc           = "$($t.Desc)"
            Author         = "$($t.Author)"
            License        = "See theme SOURCE.txt / LICENSE.md (personal use only)"
            Contact        = "$($t.Source)"
            Type           = 7
            FileName       = "loop.mp4"
            Arguments      = ""
            IsAbsolutePath = $false
            Id             = $null
            Tags           = $null
            Version        = 0
        }
        $json = $info | ConvertTo-Json -Depth 4
        [System.IO.File]::WriteAllText($infoPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    }
}

function Get-AIWPLivelyThemeDir([string]$ThemeId) {
    return (Join-Path $env:LOCALAPPDATA ("Lively Wallpaper\Library\wallpapers\aiwp-" + $ThemeId))
}

function Invoke-AIWPLivelyCmd {
    param([string[]]$CmdArgs)
    $livelyExe = Find-AIWPLivelyExe
    if (-not $livelyExe) { throw "Lively.exe not found." }

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $out = (& $livelyExe @CmdArgs 2>&1 | Out-String).Trim()
        return [PSCustomObject]@{
            ExitCode = $LASTEXITCODE
            Output   = $out
        }
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

function Ensure-AIWPLivelyRunning {
    $livelyExe = Find-AIWPLivelyExe
    if (-not $livelyExe) {
        throw "Lively Wallpaper is not installed."
    }

    # Clean up any stray Session-0 Lively processes that cannot render to the desktop
    Get-Process -Name "Lively" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq 0 } | Stop-Process -Force -ErrorAction SilentlyContinue

    $running = Get-Process -Name "Lively" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -gt 0 }
    if (-not $running) {
        $settingsPath = Join-Path $env:LOCALAPPDATA "Lively Wallpaper\Settings.json"
        if (Test-Path $settingsPath) {
            try {
                $s = Get-Content -Path $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $s.IsFirstRun = $false
                $s.AudioVolumeGlobal = 0
                $s.ScreensaverLockOnResume = $true
                $s.Startup = $true
                [System.IO.File]::WriteAllText($settingsPath, ($s | ConvertTo-Json -Depth 10), (New-Object System.Text.UTF8Encoding($false)))
            } catch {}
        }

        Start-Process -FilePath $livelyExe -ArgumentList "--showApp false"
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Milliseconds 400
            $running = Get-Process -Name "Lively" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -gt 0 }
            if ($running) { break }
        }
        Start-Sleep -Seconds 2
    }
}

function Set-AIWPLiveDesktopWallpaper {
    param(
        [Parameter(Mandatory=$true)]$Theme
    )

    Set-AIWPStaticDesktopWallpaper -ImagePath $Theme.Frame
    Register-AIWPLivelyLibraryThemes
    Ensure-AIWPLivelyRunning

    $null = Invoke-AIWPLivelyCmd -CmdArgs @("app", "--volume", "0")

    $libDir = Get-AIWPLivelyThemeDir $Theme.Id
    $target = if (Test-Path (Join-Path $libDir "LivelyInfo.json")) { $libDir } else { $Theme.Video }

    Add-Type -AssemblyName System.Windows.Forms
    $screenCount = [Math]::Max(1, [System.Windows.Forms.Screen]::AllScreens.Count)
    $outputs = @()
    for ($m = 1; $m -le $screenCount; $m++) {
        $res = Invoke-AIWPLivelyCmd -CmdArgs @("setwp", "--file", $target, "--monitor", [string]$m)
        if ($res.Output) { $outputs += "monitor${m}: $($res.Output)" }
    }
    return ($outputs -join "`n").Trim()
}

function Stop-AIWPLiveDesktopWallpaper {
    $running = Get-Process -Name "Lively" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -gt 0 }
    if ($running) {
        $null = Invoke-AIWPLivelyCmd -CmdArgs @("closewp", "--monitor", "-1")
    }
}
