# One-click installer for AI Wallpaper (Windows 11)
# Live desktop wallpaper (Lively) + Windows 11 Lock Screen + Zero-Flash Zero-NVIDIA-Overlay Boot/Unlock Intro + BGM.

[CmdletBinding()]
param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE "AIWallpaper"),
    [string]$Theme = "antigravity",
    [switch]$UseOriginalDeepSeek,
    [switch]$SkipLivelyInstall
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$aiwpRootSrc = Split-Path -Parent $scriptDir
$repoRoot = Split-Path -Parent $aiwpRootSrc
$themesOverlay = Join-Path $aiwpRootSrc "themes"

Write-Host "=== AI Wallpaper Windows 11 安装程序 ===" -ForegroundColor Cyan
Write-Host "安装目录: $InstallDir"

# 1. Check / install Lively Wallpaper (for live desktop wallpaper + bundled mpv.exe)
function Find-LivelyExeLocal {
    foreach ($cand in @(
        (Join-Path $env:LOCALAPPDATA "Programs\Lively Wallpaper\Lively.exe"),
        "C:\Program Files\Lively Wallpaper\Lively.exe",
        "C:\Program Files (x86)\Lively Wallpaper\Lively.exe"
    )) {
        if (Test-Path $cand) { return $cand }
    }
    return $null
}

$livelyExe = Find-LivelyExeLocal
if (-not $livelyExe -and -not $SkipLivelyInstall) {
    Write-Host "未检测到 Lively Wallpaper，尝试通过 winget 自动安装..." -ForegroundColor Yellow
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        & winget install --id rocksdanister.LivelyWallpaper -e --accept-source-agreements --accept-package-agreements
        $livelyExe = Find-LivelyExeLocal
    }
}
if (-not $livelyExe) {
    Write-Warning "尚未检测到 Lively Wallpaper。请先安装 Lively Wallpaper (https://github.com/rocksdanister/lively/releases)，再重新运行本脚本，或使用 -SkipLivelyInstall 仅安装静态壁纸与脚本。"
    if (-not $SkipLivelyInstall) { exit 1 }
} else {
    Write-Host "已检测到 Lively Wallpaper: $livelyExe" -ForegroundColor Green
}

# 2. Stop running daemon before updating binary
Get-Process -Name "AIWallpaperUnlockDaemon" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 300

# 3. Copy CLI, library scripts, and daemon C# sources
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir "lib") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir "daemon") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir "themes") | Out-Null

Copy-Item -Path (Join-Path $scriptDir "ai-wallpaper.ps1") -Destination $InstallDir -Force
Copy-Item -Path (Join-Path $scriptDir "ai-wallpaper.cmd") -Destination $InstallDir -Force
Copy-Item -Path (Join-Path $scriptDir "lib\*") -Destination (Join-Path $InstallDir "lib") -Force
Copy-Item -Path (Join-Path $scriptDir "daemon\*.cs") -Destination (Join-Path $InstallDir "daemon") -Force

# 4. Compile zero-flash / zero-NVIDIA-Overlay C# unlock daemon using built-in .NET Framework csc.exe
$cscCandidates = @(
    "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe"
)
$csc = $cscCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $csc) {
    throw "未找到 .NET Framework 4.x 编译器 csc.exe，无法编译 AIWallpaperUnlockDaemon.exe"
}
$daemonDir = Join-Path $InstallDir "daemon"
$daemonExe = Join-Path $daemonDir "AIWallpaperUnlockDaemon.exe"
$csFiles = @("Config.cs", "SessionState.cs", "CurtainForm.cs", "MpvController.cs", "SessionWatcher.cs", "Program.cs") |
    ForEach-Object { Join-Path $daemonDir $_ }

Write-Host "正在编译零闪现解锁守护进程 AIWallpaperUnlockDaemon.exe..."
& $csc /nologo /target:winexe /optimize+ /platform:x64 `
    /r:System.Windows.Forms.dll `
    /r:System.Drawing.dll `
    /r:System.Web.Extensions.dll `
    /r:System.ServiceProcess.dll `
    "/out:$daemonExe" @csFiles
if ($LASTEXITCODE -ne 0) {
    throw "AIWallpaperUnlockDaemon.exe 编译失败 (exit=$LASTEXITCODE)"
}
Write-Host "编译成功: $daemonExe" -ForegroundColor Green

# 5. Assemble 4 themes from upstream assets + overlay BGM/frames/DeepSeek DSH
$themeIds = @("antigravity", "claude", "codex", "deepseek")
foreach ($id in $themeIds) {
    $dstTheme = Join-Path $InstallDir ("themes\" + $id)
    New-Item -ItemType Directory -Force -Path $dstTheme | Out-Null
    $overlayDir = Join-Path $themesOverlay $id
    $upstreamAssets = Join-Path $repoRoot ($id + "\assets")

    if ($id -eq "deepseek" -and -not $UseOriginalDeepSeek -and (Test-Path (Join-Path $overlayDir "intro.mp4"))) {
        # Use custom DeepSeek DSH 2K animation + embedded BGM
        Get-ChildItem -Path $dstTheme -Filter "bgm.*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        Copy-Item -Path (Join-Path $overlayDir "*") -Destination $dstTheme -Force
    } else {
        # Copy upstream videos & license verbatim (CC BY-NC-ND 4.0)
        foreach ($vf in @("intro.mp4", "loop.mp4", "LICENSE.md")) {
            $src = Join-Path $upstreamAssets $vf
            if (Test-Path $src) {
                Copy-Item -Path $src -Destination (Join-Path $dstTheme $vf) -Force
            }
        }
        # Overlay meta.env, BGM, frames, and credits
        if (Test-Path $overlayDir) {
            foreach ($ov in (Get-ChildItem -Path $overlayDir -File)) {
                if ($id -eq "deepseek" -and $UseOriginalDeepSeek -and $ov.Name -in @("intro.mp4", "loop.mp4", "SOURCE.txt")) {
                    continue
                }
                Copy-Item -Path $ov.FullName -Destination (Join-Path $dstTheme $ov.Name) -Force
            }
        }
    }
    Write-Host "已部署主题: $id"
}

# 6. Initialize default state.json if absent (gaming-friendly: screensaver off, BGM volume 85%)
$statePath = Join-Path $InstallDir "state.json"
if (-not (Test-Path $statePath)) {
    $initState = [ordered]@{
        WallpaperTheme     = $Theme
        LockTheme          = $Theme
        DesktopMode        = "live"
        ScreensaverEnabled = $false
        UnlockIntro        = $true
        IntroVolume        = 80
        BgmEnabled         = $true
        BgmVolume          = 85
    }
    $initState | ConvertTo-Json -Depth 4 | Set-Content -Path $statePath -Encoding UTF8
}

# 7. Add InstallDir to User PATH + broadcast WM_SETTINGCHANGE + WindowsApps shim
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$parts = @()
if ($userPath) { $parts = $userPath -split ';' | Where-Object { $_ -ne '' } }
if ($parts -notcontains $InstallDir) {
    $newPath = (($parts + $InstallDir) -join ';')
    [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
}
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AIWPEnvBroadcast {
    [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
    public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
"@ -ErrorAction SilentlyContinue
$res = [UIntPtr]::Zero
[void][AIWPEnvBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, "Environment", 2, 1000, [ref]$res)

$winApps = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps"
if (Test-Path $winApps) {
    $shim = "@echo off`r`ncall `"$InstallDir\ai-wallpaper.cmd`" %*`r`n"
    Set-Content -Path (Join-Path $winApps "ai-wallpaper.cmd") -Value $shim -Encoding ASCII
}

# 8. Create Desktop and Start Menu shortcuts for interactive theme switcher
try {
    $ws = New-Object -ComObject WScript.Shell
    $shortcutTargets = @(
        (Join-Path ([Environment]::GetFolderPath("Desktop")) "AI Wallpaper 切换器.lnk"),
        (Join-Path ([Environment]::GetFolderPath("Programs")) "AI Wallpaper 切换器.lnk")
    )
    foreach ($lnkPath in $shortcutTargets) {
        $sc = $ws.CreateShortcut($lnkPath)
        $sc.TargetPath = "powershell.exe"
        $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$InstallDir\ai-wallpaper.ps1`" menu"
        $sc.WorkingDirectory = $InstallDir
        $sc.Description = "AI Wallpaper 主题切换器"
        $sc.Save()
    }
} catch {
    Write-Warning "创建快捷方式失败: $($_.Exception.Message)"
}

# 9. Apply initial theme (Lively live desktop + Win11 LockScreen + AtLogOn zero-flash daemon)
Write-Host "正在应用初始主题: $Theme ..."
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $InstallDir "ai-wallpaper.ps1") set $Theme

Write-Host ""
Write-Host "安装完成！常用命令:" -ForegroundColor Green
Write-Host "  ai-wallpaper list               # 查看全部 4 套主题"
Write-Host "  ai-wallpaper set deepseek       # 切换主题 (antigravity / claude / codex / deepseek)"
Write-Host "  ai-wallpaper intro              # 立即试播解锁动画与配乐 (Esc/空格跳过)"
Write-Host "  ai-wallpaper bgm-volume 85      # 调节背景音乐音量 (0~100)"
Write-Host "  ai-wallpaper menu               # 打开图形切换菜单"
