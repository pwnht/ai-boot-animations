# AI Wallpaper CLI for Windows 11: manages 4 themes from ai-boot-animations (Lively + Native LockScreen + Unlock Intro + BGM).
param(
    [Parameter(Position=0)][string]$Command = "status",
    [Parameter(Position=1)][string]$Arg1 = "",
    [Parameter(Position=2)][string]$Arg2 = ""
)

$ErrorActionPreference = "Stop"
if ([Console]::IsOutputRedirected) {
    $OutputEncoding = [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
}

$libDir = Join-Path $PSScriptRoot "lib"
. (Join-Path $libDir "Config.ps1")
. (Join-Path $libDir "Session.ps1")
. (Join-Path $libDir "Desktop.ps1")
. (Join-Path $libDir "LockScreen.ps1")
. (Join-Path $libDir "Intro.ps1")

function Show-Usage {
    @"
用法: ai-wallpaper <命令> [参数]

命令:
  set <theme>                  同时切换桌面壁纸与系统锁屏 (支持 antigravity/gemini, claude, codex/gpt, deepseek)
  wallpaper <theme>            仅切换桌面壁纸主题
  lock-theme <theme>           仅切换系统锁屏主题
  mode <live|static>           切换桌面模式: live (Lively 动态视频) | static (静态高清壁纸)
  screensaver <on|off|show>    开启/关闭 Lively 视频屏保，或立即预览屏保
  unlock-intro <on|off>        开启/关闭解锁后自动播放开屏动画与音乐
  intro-volume <0-100>         调节解锁开屏动画总音量 (默认 80)
  bgm <on|off>                 开启/关闭背景音乐混音 (默认开启, 人声响起时自动轻压 BGM)
  bgm-volume <0-100>           调节背景音乐音量占比 (默认 45)
  set-bgm <theme|all> <文件>   替换指定主题(或全部主题)的背景音乐 (mp3/flac/ogg/wav/m4a)
  intro [theme]                立即全屏试播开屏动画与音乐 (按 Esc/空格/点击跳过)
  next                         轮换到下一套主题 (同步切换壁纸与锁屏)
  apply                        应用当前已保存的壁纸、锁屏、屏保与解锁动画设置
  lock                         立即锁定 Windows
  menu                         打开图形切换器窗口
  list                         列出所有已部署主题
  status                       查看当前配置与运行状态
"@ | Write-Output
}

function Apply-CurrentState {
    if (-not (Test-AIWPInteractiveSession)) {
        $rc = Invoke-AIWPInDesktopSession -ScriptPath $PSCommandPath -Arguments @("apply") -TimeoutSeconds 45
        if ($rc -ne 0) { exit $rc }
        return
    }

    $state = Get-AIWPState
    $wpTheme = Resolve-AIWPTheme $state.WallpaperTheme
    $lockTheme = Resolve-AIWPTheme $state.LockTheme

    if ($state.DesktopMode -eq "live") {
        $liveOut = Set-AIWPLiveDesktopWallpaper -Theme $wpTheme
        if ($liveOut) { Write-Output $liveOut }
    } else {
        Stop-AIWPLiveDesktopWallpaper
        Set-AIWPStaticDesktopWallpaper -ImagePath $wpTheme.Frame
    }

    $lockApplied = Set-AIWPNativeLockScreen -ImagePath $lockTheme.Frame
    $scrApplied = Set-AIWPScreensaverConfig -Enabled ([bool]$state.ScreensaverEnabled)
    $unlockApplied = Sync-AIWPUnlockTrigger -Enabled ([bool]$state.UnlockIntro)

    Write-Output "桌面壁纸: $($wpTheme.Id) ($($wpTheme.Label) · $($wpTheme.Desc)) [模式=$($state.DesktopMode)]"
    Write-Output "系统锁屏: $($lockTheme.Id) ($($lockTheme.Label) · $($lockTheme.Desc)) -> $lockApplied"
    Write-Output "视频屏保: $scrApplied"
    Write-Output "解锁动画: $unlockApplied (总音量=$($state.IntroVolume)%, BGM=$(if ($state.BgmEnabled) { '开启/' + $state.BgmVolume + '%' } else { '关闭' }))"
}

switch ($Command.ToLowerInvariant()) {
    "set" {
        $t = Resolve-AIWPTheme $Arg1
        if (-not $t) { Write-Error "未知主题: $Arg1"; Show-Usage; exit 2 }
        $s = Get-AIWPState
        $s.WallpaperTheme = $t.Id
        $s.LockTheme = $t.Id
        Save-AIWPState $s
        Apply-CurrentState
    }
    "wallpaper" {
        $t = Resolve-AIWPTheme $Arg1
        if (-not $t) { Write-Error "未知主题: $Arg1"; Show-Usage; exit 2 }
        $s = Get-AIWPState
        $s.WallpaperTheme = $t.Id
        Save-AIWPState $s
        Apply-CurrentState
    }
    "lock-theme" {
        $t = Resolve-AIWPTheme $Arg1
        if (-not $t) { Write-Error "未知主题: $Arg1"; Show-Usage; exit 2 }
        $s = Get-AIWPState
        $s.LockTheme = $t.Id
        Save-AIWPState $s
        Apply-CurrentState
    }
    "mode" {
        $m = $Arg1.ToLowerInvariant()
        if ($m -notin @("live", "static")) { Write-Error "无效模式: $Arg1 (可选 live | static)"; exit 2 }
        $s = Get-AIWPState
        $s.DesktopMode = $m
        Save-AIWPState $s
        Apply-CurrentState
    }
    "screensaver" {
        $a = $Arg1.ToLowerInvariant()
        switch ($a) {
            "on" {
                $s = Get-AIWPState; $s.ScreensaverEnabled = $true; Save-AIWPState $s
                Apply-CurrentState
            }
            "off" {
                $s = Get-AIWPState; $s.ScreensaverEnabled = $false; Save-AIWPState $s
                Apply-CurrentState
            }
            "show" {
                if (-not (Test-AIWPInteractiveSession)) {
                    $rc = Invoke-AIWPInDesktopSession -ScriptPath $PSCommandPath -Arguments @("screensaver", "show")
                    exit $rc
                }
                Ensure-AIWPLivelyRunning
                $r = Invoke-AIWPLivelyCmd -CmdArgs @("screensaver", "--show", "true", "--fadeIn", "true")
                if ($r.Output) { Write-Output $r.Output }
            }
            default { Write-Error "用法: ai-wallpaper screensaver <on|off|show>"; exit 2 }
        }
    }
    "unlock-intro" {
        $a = $Arg1.ToLowerInvariant()
        $s = Get-AIWPState
        switch ($a) {
            "on"  { $s.UnlockIntro = $true }
            "off" { $s.UnlockIntro = $false }
            default { Write-Error "用法: ai-wallpaper unlock-intro <on|off>"; exit 2 }
        }
        Save-AIWPState $s
        $res = Sync-AIWPUnlockTrigger -Enabled ([bool]$s.UnlockIntro)
        Write-Output "解锁后播放开屏动画与音乐: $res"
    }
    "intro-volume" {
        $v = 0
        if (-not [int]::TryParse($Arg1, [ref]$v) -or $v -lt 0 -or $v -gt 100) {
            Write-Error "无效音量: $Arg1 (范围 0 ~ 100)"
            exit 2
        }
        $s = Get-AIWPState
        $s.IntroVolume = $v
        Save-AIWPState $s
        Write-Output "解锁开屏动画总音量: ${v}%"
    }
    "bgm" {
        $a = $Arg1.ToLowerInvariant()
        $s = Get-AIWPState
        switch ($a) {
            "on"  { $s.BgmEnabled = $true }
            "off" { $s.BgmEnabled = $false }
            default { Write-Error "用法: ai-wallpaper bgm <on|off>"; exit 2 }
        }
        Save-AIWPState $s
        Write-Output "开屏背景音乐: $a"
    }
    "bgm-volume" {
        $v = 0
        if (-not [int]::TryParse($Arg1, [ref]$v) -or $v -lt 0 -or $v -gt 100) {
            Write-Error "无效音量: $Arg1 (范围 0 ~ 100)"
            exit 2
        }
        $s = Get-AIWPState
        $s.BgmVolume = $v
        Save-AIWPState $s
        Write-Output "背景音乐音量占比: ${v}%"
    }
    "set-bgm" {
        if (-not $Arg1 -or -not $Arg2) { Write-Error "用法: ai-wallpaper set-bgm <theme|all> <音频文件路径>"; exit 2 }
        if (-not (Test-Path $Arg2)) { Write-Error "音频文件不存在: $Arg2"; exit 2 }
        $ext = ([System.IO.Path]::GetExtension($Arg2)).TrimStart('.').ToLowerInvariant()
        if ($ext -notin @("mp3", "flac", "ogg", "wav", "m4a")) {
            Write-Error "支持格式: mp3 / flac / ogg / wav / m4a"
            exit 2
        }
        $targets = if ($Arg1.ToLowerInvariant() -eq "all") {
            @(Get-AIWPThemes)
        } else {
            $one = Resolve-AIWPTheme $Arg1
            if (-not $one) { Write-Error "未知主题: $Arg1"; exit 2 }
            @($one)
        }
        foreach ($t in $targets) {
            Get-ChildItem -Path $t.Dir -Filter "bgm.*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
            Copy-Item -Path $Arg2 -Destination (Join-Path $t.Dir ("bgm." + $ext)) -Force
        }
        Write-Output "已更新背景音乐 ($Arg1): $Arg2"
    }
    "intro" {
        if (-not (Test-AIWPInteractiveSession)) {
            $passArgs = @("intro")
            if ($Arg1) { $passArgs += $Arg1 }
            $rc = Invoke-AIWPInDesktopSession -ScriptPath $PSCommandPath -Arguments $passArgs
            exit $rc
        }
        $s = Get-AIWPState
        $t = if ($Arg1) { Resolve-AIWPTheme $Arg1 } else { Resolve-AIWPTheme $s.LockTheme }
        if (-not $t) { Write-Error "未知主题: $Arg1"; exit 2 }
        $st = Invoke-AIWPIntroAnimation -Theme $t -Volume $s.IntroVolume -BgmEnabled ([bool]$s.BgmEnabled) -BgmVolume $s.BgmVolume
        Write-Output "正在播放开屏动画与音乐: $($t.Id) ($($t.Label) · $($t.Desc)) [总音量=$($s.IntroVolume)%, BGM=$(if ($s.BgmEnabled) { $s.BgmVolume.ToString() + '%' } else { '关' }), 状态=$st]"
    }
    "unlock-event" {
        $s = Get-AIWPState
        if (-not $s.UnlockIntro) { exit 0 }
        $t = Resolve-AIWPTheme $s.LockTheme
        if ($t -and (Test-Path $t.Intro)) {
            $null = Invoke-AIWPIntroAnimation -Theme $t -Volume $s.IntroVolume -BgmEnabled ([bool]$s.BgmEnabled) -BgmVolume $s.BgmVolume -DelayMs 350
        }
    }
    "next" {
        $themes = @(Get-AIWPThemes)
        $s = Get-AIWPState
        $idx = 0
        for ($i = 0; $i -lt $themes.Count; $i++) {
            if ($themes[$i].Id -eq $s.WallpaperTheme) { $idx = ($i + 1) % $themes.Count; break }
        }
        $nextTheme = $themes[$idx]
        $s.WallpaperTheme = $nextTheme.Id
        $s.LockTheme = $nextTheme.Id
        Save-AIWPState $s
        Apply-CurrentState
    }
    "apply" {
        Apply-CurrentState
    }
    "lock" {
        if (-not (Test-AIWPInteractiveSession)) {
            $rc = Invoke-AIWPInDesktopSession -ScriptPath $PSCommandPath -Arguments @("lock")
            exit $rc
        }
        & rundll32.exe user32.dll,LockWorkStation
    }
    "menu" {
        $menuPath = Join-Path $libDir "Menu.ps1"
        if (-not (Test-AIWPInteractiveSession)) {
            $rc = Invoke-AIWPInDesktopSession -ScriptPath $menuPath
            exit $rc
        }
        & powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $menuPath
    }
    "list" {
        $s = Get-AIWPState
        foreach ($t in (Get-AIWPThemes)) {
            $marks = ""
            if ($t.Id -eq $s.WallpaperTheme) { $marks += " [壁纸]" }
            if ($t.Id -eq $s.LockTheme) { $marks += " [锁屏]" }
            "{0,-12} {1,-22} {2}{3}" -f $t.Id, $t.Label, $t.Desc, $marks | Write-Output
        }
    }
    "status" {
        $s = Get-AIWPState
        $wp = Resolve-AIWPTheme $s.WallpaperTheme
        $lk = Resolve-AIWPTheme $s.LockTheme
        $livelyProc = Get-Process -Name "Lively" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -gt 0 }
        $unlockTask = Get-ScheduledTask -TaskName "AIWallpaperUnlockIntro" -ErrorAction SilentlyContinue
        Write-Output "桌面壁纸: $($wp.Id) ($($wp.Label) · $($wp.Desc)) [模式=$($s.DesktopMode)]"
        Write-Output "系统锁屏: $($lk.Id) ($($lk.Label) · $($lk.Desc))"
        Write-Output "视频屏保: $(if ($s.ScreensaverEnabled) { '已开启 (Lively.scr)' } else { '已关闭' })"
        Write-Output "解锁动画: $(if ($s.UnlockIntro) { '已开启 (总音量=' + $s.IntroVolume + '%, BGM=' + $(if ($s.BgmEnabled) { '开启/' + $s.BgmVolume + '%' } else { '关闭' }) + ', 任务=' + $(if ($unlockTask) { $unlockTask.State } else { '未注册' }) + ')' } else { '已关闭' })"
        Write-Output "Lively 进程: $(if ($livelyProc) { '运行中 (PID=' + ($livelyProc.Id -join ',') + ')' } else { '未运行' })"
        Write-Output "配置文件: $Script:AIWP_STATE_FILE"
    }
    default {
        Show-Usage
    }
}
