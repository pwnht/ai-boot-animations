# AI 开机动画 · 合并版 —— 安装 / 重新编译
# 编译 src\AIBootAnimations.cs → 项目根目录的 AIBootAnimations.exe（和 assets\ 放在一起）
# → 第一次安装时把原版四个小程序（Claude / GPT / Gemini / DeepSeek 开机动画）的设置迁移过来；
#   发现装着原版时先列出来问一句，同意了才用它们自带的 uninstall.ps1 卸掉（免得同一个窗口上叠两层动画）
# → 设为开机自启 → 启动并弹出设置窗口。
# 不会修改 Claude、ChatGPT、Antigravity、DeepSeek Harness 的任何文件。
# 用法：powershell -ExecutionPolicy Bypass -File install.ps1
#   -OnlyAssets：只下载缺的动画素材，不编译不安装
#   -RemoveOld / -KeepOld：不问，直接卸掉 / 保留原版小程序（给脚本和自动测试用）
param([switch]$OnlyAssets, [switch]$RemoveOld, [switch]$KeepOld)
$ErrorActionPreference = 'Stop'
$name = 'AIBootAnimations'
$root = $PSScriptRoot
$exe = Join-Path $root "$name.exe"
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (-not (Test-Path $run)) { New-Item -Path $run -Force | Out-Null }   # 有的电脑上这个键本来不存在

# 0. 动画素材（intro.mp4 / loop.mp4 / loop-x2.mp4）不放在本仓库里：缺的话从原作者仓库的 Release 下载对应的 Windows 包，
#    原样取出（文件一个字节都不改）。素材的授权和来源见 assets\<应用>\LICENSE.md、CREDITS.md
#    still = $true 表示这个 tag 的包里带 intro-last.png：旧安装缺这张图时会重新下一次包、连视频一起换成同一版
#    （单独版发了带图的新版后，把 tag 升上去、still 改成 $true）
$releases = [ordered]@{
  claude      = @{ tag = 'v1.2.6';        zip = 'ClaudeBootAnimation-Windows.zip';      still = $false }
  gpt         = @{ tag = 'gpt-v1.2.5';    zip = 'GPTBootAnimation-Windows.zip';         still = $false }
  antigravity = @{ tag = 'gemini-v1.1.0'; zip = 'AntigravityBootAnimation-Windows.zip'; still = $false }
  deepseek    = @{ tag = 'deepseek-v1.0.1'; zip = 'DeepSeekBootAnimation-Windows.zip';  still = $false }
}
$media = @('intro.mp4', 'loop.mp4', 'loop-x2.mp4')
foreach ($k in $releases.Keys) {
  $dst = Join-Path $root "assets\$k"
  $r = $releases[$k]
  $needMedia = [bool]($media | Where-Object { -not (Test-Path (Join-Path $dst $_)) })
  # -OnlyAssets 只补缺的视频，不做补图（补图要停掉正在运行的合并版，而 -OnlyAssets 不会再把它开起来）
  $needStill = $r.still -and -not $OnlyAssets -and -not (Test-Path (Join-Path $dst 'intro-last.png'))
  if (-not $needMedia -and -not $needStill) { continue }
  $url = "https://github.com/wynneceles/ai-boot-animations/releases/download/$($r.tag)/$($r.zip)"
  $tmp = Join-Path $env:TEMP ('aiba-' + [guid]::NewGuid().ToString('N'))
  try {
    New-Item -ItemType Directory -Force -Path $tmp, $dst | Out-Null
    Write-Host "下载 $k 的动画素材（原作者 Release $($r.tag)，约 50MB）…"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile "$tmp\pkg.zip"
    Expand-Archive -Path "$tmp\pkg.zip" -DestinationPath "$tmp\x" -Force
    $assets = Get-ChildItem "$tmp\x" -Recurse -Directory -Filter assets | Select-Object -First 1
    if (-not $assets) { throw "包里没有 assets 目录" }
    $files = @($media)
    $stillSrc = Join-Path $assets.FullName 'intro-last.png'
    if (Test-Path $stillSrc -PathType Leaf) { $files += 'intro-last.png' } elseif (-not $needMedia) { throw "包里没有 intro-last.png" }
    foreach ($f in $files) { if (-not (Test-Path (Join-Path $assets.FullName $f) -PathType Leaf)) { throw "包里缺 $f" } }
    if ($needMedia) {
      # 新装：视频本来就不全，直接取；开屏最后一帧是可选的，取不到不挡安装
      foreach ($f in $media) { Copy-Item (Join-Path $assets.FullName $f) $dst -Force }
      if ($files -contains 'intro-last.png') {
        try { Copy-Item $stillSrc $dst -Force } catch { Write-Warning "取 $k 的开屏最后一帧没成功：$($_.Exception.Message)" }
      }
    } else {
      # 旧安装补图：四个文件同版一起换。先复制到暂存目录（这一步失败不用停程序），
      # 再停掉正在用视频的合并版、逐个换上；换到一半失败就把旧文件放回去，放不回去的备份留着并报出位置
      $stage = Join-Path $dst ('.update-' + [guid]::NewGuid().ToString('N'))
      New-Item -ItemType Directory -Force -Path $stage | Out-Null
      $keepStage = $false
      try {
        foreach ($f in $files) { Copy-Item (Join-Path $assets.FullName $f) (Join-Path $stage $f) -Force }
        Get-Process $name -ErrorAction SilentlyContinue | Stop-Process -Force
        Get-Process $name -ErrorAction SilentlyContinue | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue
        if (Get-Process $name -ErrorAction SilentlyContinue) { throw "合并版没能停下来，原来的视频没动" }
        $done = @()
        try {
          foreach ($f in $files) {
            $cur = Join-Path $dst $f
            if (Test-Path $cur) { Move-Item $cur (Join-Path $stage "$f.old") -Force }
            $done += $f
            Move-Item (Join-Path $stage $f) $cur -Force
          }
        } catch {
          $why = $_.Exception.Message
          $lost = @()
          foreach ($f in $done) {
            $cur = Join-Path $dst $f; $old = Join-Path $stage "$f.old"
            try {
              if (Test-Path $old) { Move-Item $old $cur -Force -ErrorAction Stop }
              elseif (Test-Path $cur) { Remove-Item $cur -Force -ErrorAction Stop }
            } catch { $lost += $f }
          }
          if ($lost.Count -gt 0) {
            $keepStage = $true
            throw "换到一半失败（$why），$($lost -join '、') 没能放回去，旧文件备份在 $stage（文件名后缀 .old），请手动拷回 $dst"
          }
          throw "换到一半失败（$why），已经把原来的视频放回去了"
        }
      } finally { if (-not $keepStage) { Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue } }
    }
  } catch {
    if ($needMedia) { throw }
    Write-Warning "补 $k 的开屏最后一帧没成功：$($_.Exception.Message)。先接着装；「背景停在开屏最后一帧」会退回放循环"
  } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
foreach ($k in $releases.Keys) {
  foreach ($f in @('intro.mp4', 'loop.mp4')) {
    if (-not (Test-Path (Join-Path $root "assets\$k\$f"))) { throw "缺少素材 assets\$k\$f" }
  }
}
if ($OnlyAssets) { Write-Host '动画素材已就绪。'; return }

# 1. 停掉正在运行的合并版，再编译
Get-Process $name -ErrorAction SilentlyContinue | Stop-Process -Force
Get-Process $name -ErrorAction SilentlyContinue | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 300
& "$root\build.ps1"

# 2. 原版小程序：先迁移设置（合并版还没有这份设置时），再问用户要不要卸掉
$cfgDir = Join-Path $env:APPDATA $name
New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
$old = [ordered]@{ claude = 'ClaudeBootAnimation'; gpt = 'GPTBootAnimation'; antigravity = 'AntigravityBootAnimation'; deepseek = 'DeepSeekBootAnimation' }
$found = @()
foreach ($k in $old.Keys) {
  $n = $old[$k]
  $src = Join-Path $env:APPDATA "$n\config.json"
  $dst = Join-Path $cfgDir "$k.json"
  if ((Test-Path $src) -and -not (Test-Path $dst)) { Copy-Item $src $dst; Write-Host "已迁移 $n 的设置 → $dst" }
  $reg = (Get-ItemProperty -Path $run -Name $n -ErrorAction SilentlyContinue).$n
  if ($reg -or (Get-Process $n -ErrorAction SilentlyContinue)) { $found += $k }
}
if ($found.Count -gt 0) {
  $names = ($found | ForEach-Object { $old[$_] }) -join '、'
  if ($RemoveOld) { $yes = $true }
  elseif ($KeepOld) { $yes = $false }
  else {
    Write-Host ''
    Write-Host "发现已经装着原版小程序：$names"
    Write-Host '合并版已经包含它们的动画。两个都开着的话，同一个窗口上会叠两层动画。'
    $ans = Read-Host '要卸掉这些原版吗？设置已经迁移过来了 [Y/n]'
    $yes = ($ans -eq '' -or $ans -match '^[yY]')
  }
  foreach ($k in $found) {
    $n = $old[$k]
    if (-not $yes) { continue }
    $reg = (Get-ItemProperty -Path $run -Name $n -ErrorAction SilentlyContinue).$n
    $oldDir = if ($reg) { Split-Path ($reg.Trim('"')) -Parent } else { $null }
    if ($oldDir -and (Test-Path (Join-Path $oldDir 'uninstall.ps1'))) {
      & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $oldDir 'uninstall.ps1') -Quiet
      Write-Host "已卸载原版 $n（$oldDir）"
    } else {
      Get-Process $n -ErrorAction SilentlyContinue | Stop-Process -Force
      Remove-ItemProperty -Path $run -Name $n -ErrorAction SilentlyContinue
      Write-Host "已停掉原版 $n"
    }
  }
  if (-not $yes) {
    Write-Host "保留了原版：$names。建议在合并版的「启动设置」里关掉对应的应用，免得叠两层。"
  }
}

# 3. 开机自启 + 启动
Set-ItemProperty -Path $run -Name $name -Value "`"$exe`""
Start-Process $exe -ArgumentList '--settings'
Write-Host ''
Write-Host "装好了：$exe"
Write-Host '   右下角托盘只有一个图标（Claude 的三颗金色小星星）：左键打开「启动设置」；右键先选应用，再调那个应用的动画。'
Write-Host '   设置文件：%APPDATA%\AIBootAnimations\settings.json；日志：%LOCALAPPDATA%\AIBootAnimations\log.txt'
