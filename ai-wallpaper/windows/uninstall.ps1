# Uninstaller for AI Wallpaper (Windows 11)
[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE "AIWallpaper")
)

$ErrorActionPreference = "Continue"
Write-Host "=== AI Wallpaper Windows 11 卸载程序 ===" -ForegroundColor Yellow

# 1. Stop daemon & unregister scheduled tasks / legacy Run entry
Get-Process -Name "AIWallpaperUnlockDaemon" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
foreach ($tn in @("AIWallpaperUnlockDaemon", "AIWallpaperUnlockIntro")) {
    $t = Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue
    if ($t) { Unregister-ScheduledTask -TaskName $tn -Confirm:$false -ErrorAction SilentlyContinue }
}
Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "AIWallpaperUnlockDaemon" -ErrorAction SilentlyContinue

# 2. Disable Lively.scr if it was enabled
$deskKey = "HKCU:\Control Panel\Desktop"
$curScr = (Get-ItemProperty -Path $deskKey -Name "SCRNSAVE.EXE" -ErrorAction SilentlyContinue).'SCRNSAVE.EXE'
if ($curScr -like "*Lively.scr*") {
    Remove-ItemProperty -Path $deskKey -Name "SCRNSAVE.EXE" -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $deskKey -Name "ScreenSaveActive" -Value "0" -ErrorAction SilentlyContinue
}

# 3. Remove WindowsApps shim & shortcuts
Remove-Item -Path (Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\ai-wallpaper.cmd") -Force -ErrorAction SilentlyContinue
Remove-Item -Path (Join-Path ([Environment]::GetFolderPath("Desktop")) "AI Wallpaper 切换器.lnk") -Force -ErrorAction SilentlyContinue
Remove-Item -Path (Join-Path ([Environment]::GetFolderPath("Programs")) "AI Wallpaper 切换器.lnk") -Force -ErrorAction SilentlyContinue

# 4. Remove Lively aiwp-* library entries
$libRoot = Join-Path $env:LOCALAPPDATA "Lively Wallpaper\Library\wallpapers"
if (Test-Path $libRoot) {
    Get-ChildItem -Path $libRoot -Directory -Filter "aiwp-*" -ErrorAction SilentlyContinue |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}

# 5. Remove InstallDir from User PATH
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($userPath) {
    $kept = ($userPath -split ';') | Where-Object { $_ -ne '' -and $_ -ne $InstallDir }
    [Environment]::SetEnvironmentVariable("Path", ($kept -join ';'), "User")
}

# 6. Remove InstallDir
if (Test-Path $InstallDir) {
    Remove-Item -Path $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "卸载完成（Lively Wallpaper 本体保留，如需卸载请在系统设置中移除）。" -ForegroundColor Green
