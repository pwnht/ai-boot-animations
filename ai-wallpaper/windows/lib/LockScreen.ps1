# Windows 11 native Lock Screen image + optional Lively video screensaver configuration.

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AIWPWin32Screensaver {
    public const int SPI_GETSCREENSAVEACTIVE = 0x0010;
    public const int SPI_SETSCREENSAVEACTIVE = 0x0011;
    public const int SPI_SETSCREENSAVETIMEOUT = 0x000F;
    public const int SPIF_UPDATEINIFILE = 0x01;
    public const int SPIF_SENDWININICHANGE = 0x02;
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(int uAction, int uParam, IntPtr lpvParam, int fuWinIni);
    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SystemParametersInfo(int uAction, int uParam, ref bool lpvParam, int fuWinIni);
}
"@ -ErrorAction SilentlyContinue

function Set-AIWPNativeLockScreen {
    param([Parameter(Mandatory=$true)][string]$ImagePath)

    if (-not (Test-Path $ImagePath)) {
        throw "Lock screen image not found: $ImagePath"
    }

    # Disable Windows Spotlight override so custom lock screen picture stays active
    $cdm = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    if (Test-Path $cdm) {
        Set-ItemProperty -Path $cdm -Name "RotatingLockScreenEnabled" -Type DWord -Value 0 -ErrorAction SilentlyContinue
        Set-ItemProperty -Path $cdm -Name "RotatingLockScreenOverlayEnabled" -Type DWord -Value 0 -ErrorAction SilentlyContinue
        Set-ItemProperty -Path $cdm -Name "SubscribedContent-338387Enabled" -Type DWord -Value 0 -ErrorAction SilentlyContinue
    }

    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime]
    $null = [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType=WindowsRuntime]

    $asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
        $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    })[0]
    $asTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
        $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
    })[0]

    $fileTask = $asTaskGeneric.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke(
        $null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($ImagePath))
    )
    $fileTask.Wait()
    $sf = $fileTask.Result

    $setTask = $asTaskAction.Invoke(
        $null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($sf))
    )
    $setTask.Wait()

    return [Windows.System.UserProfile.LockScreen]::OriginalImageFile.LocalPath
}

function Set-AIWPScreensaverConfig {
    param(
        [Parameter(Mandatory=$true)][bool]$Enabled,
        [int]$TimeoutSeconds = 300
    )

    $deskKey = "HKCU:\Control Panel\Desktop"
    $scrCandidates = @(
        "C:\Windows\System32\Lively.scr",
        "C:\Windows\SysWOW64\Lively.scr",
        (Join-Path $Script:AIWP_ROOT "bin\Lively.scr")
    )
    $scrPath = $scrCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
    $flags = [AIWPWin32Screensaver]::SPIF_UPDATEINIFILE -bor [AIWPWin32Screensaver]::SPIF_SENDWININICHANGE

    if ($Enabled -and $scrPath) {
        Set-ItemProperty -Path $deskKey -Name "SCRNSAVE.EXE" -Value $scrPath
        Set-ItemProperty -Path $deskKey -Name "ScreenSaveActive" -Value "1"
        Set-ItemProperty -Path $deskKey -Name "ScreenSaveTimeOut" -Value ([string]$TimeoutSeconds)
        Set-ItemProperty -Path $deskKey -Name "ScreenSaverIsSecure" -Value "1"
        [void][AIWPWin32Screensaver]::SystemParametersInfo([AIWPWin32Screensaver]::SPI_SETSCREENSAVETIMEOUT, $TimeoutSeconds, [IntPtr]::Zero, $flags)
        [void][AIWPWin32Screensaver]::SystemParametersInfo([AIWPWin32Screensaver]::SPI_SETSCREENSAVEACTIVE, 1, [IntPtr]::Zero, $flags)
        return $scrPath
    } elseif (-not $Enabled) {
        Remove-ItemProperty -Path $deskKey -Name "SCRNSAVE.EXE" -ErrorAction SilentlyContinue
        Set-ItemProperty -Path $deskKey -Name "ScreenSaveActive" -Value "0"
        Set-ItemProperty -Path $deskKey -Name "ScreenSaverIsSecure" -Value "0"
        [void][AIWPWin32Screensaver]::SystemParametersInfo([AIWPWin32Screensaver]::SPI_SETSCREENSAVEACTIVE, 0, [IntPtr]::Zero, $flags)
        return "disabled"
    }
    return "missing"
}
