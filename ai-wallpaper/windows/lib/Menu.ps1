# Native Windows Forms dark GUI switcher for AI Wallpaper (Catppuccin Mocha palette).
param()

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

. (Join-Path $PSScriptRoot "Config.ps1")

$cliScript = Join-Path (Split-Path -Parent $PSScriptRoot) "ai-wallpaper.ps1"
$themes = @(Get-AIWPThemes)
$state = Get-AIWPState

[System.Windows.Forms.Application]::EnableVisualStyles()

$bg = [System.Drawing.Color]::FromArgb(30, 30, 46)
$surface = [System.Drawing.Color]::FromArgb(49, 50, 68)
$fg = [System.Drawing.Color]::FromArgb(205, 214, 244)
$accent = [System.Drawing.Color]::FromArgb(137, 180, 250)
$accentText = [System.Drawing.Color]::FromArgb(30, 30, 46)
$muted = [System.Drawing.Color]::FromArgb(166, 173, 200)

$form = New-Object System.Windows.Forms.Form
$form.Text = "AI Wallpaper 切换器"
$form.Size = New-Object System.Drawing.Size(540, 560)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false
$form.BackColor = $bg
$form.ForeColor = $fg
$form.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 10)

$title = New-Object System.Windows.Forms.Label
$title.Text = "AI Wallpaper · 动态壁纸、锁屏与有声解锁动画"
$title.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 13, [System.Drawing.FontStyle]::Bold)
$title.ForeColor = $accent
$title.Location = New-Object System.Drawing.Point(22, 18)
$title.AutoSize = $true
$form.Controls.Add($title)

$sub = New-Object System.Windows.Forms.Label
$sub.Text = "素材来源: wynneceles/ai-boot-animations + Kevin MacLeod CC-BY 背景音乐"
$sub.ForeColor = $muted
$sub.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 8.5)
$sub.Location = New-Object System.Drawing.Point(24, 48)
$sub.AutoSize = $true
$form.Controls.Add($sub)

$lblWp = New-Object System.Windows.Forms.Label
$lblWp.Text = "桌面壁纸主题:"
$lblWp.Location = New-Object System.Drawing.Point(24, 86)
$lblWp.AutoSize = $true
$form.Controls.Add($lblWp)

$cbWp = New-Object System.Windows.Forms.ComboBox
$cbWp.DropDownStyle = "DropDownList"
$cbWp.Location = New-Object System.Drawing.Point(150, 82)
$cbWp.Size = New-Object System.Drawing.Size(350, 28)
$cbWp.BackColor = $surface
$cbWp.ForeColor = $fg
$cbWp.FlatStyle = "Flat"
$form.Controls.Add($cbWp)

$chkSync = New-Object System.Windows.Forms.CheckBox
$chkSync.Text = "锁屏 / 解锁动画与桌面使用同一套主题"
$chkSync.Location = New-Object System.Drawing.Point(150, 120)
$chkSync.AutoSize = $true
$chkSync.Checked = ($state.WallpaperTheme -eq $state.LockTheme)
$form.Controls.Add($chkSync)

$lblLock = New-Object System.Windows.Forms.Label
$lblLock.Text = "锁屏与解锁主题:"
$lblLock.Location = New-Object System.Drawing.Point(24, 156)
$lblLock.AutoSize = $true
$form.Controls.Add($lblLock)

$cbLock = New-Object System.Windows.Forms.ComboBox
$cbLock.DropDownStyle = "DropDownList"
$cbLock.Location = New-Object System.Drawing.Point(150, 152)
$cbLock.Size = New-Object System.Drawing.Size(350, 28)
$cbLock.BackColor = $surface
$cbLock.ForeColor = $fg
$cbLock.FlatStyle = "Flat"
$cbLock.Enabled = -not $chkSync.Checked
$form.Controls.Add($cbLock)

for ($i = 0; $i -lt $themes.Count; $i++) {
    $t = $themes[$i]
    $display = "$($t.Label) · $($t.Desc) [$($t.Id)]"
    [void]$cbWp.Items.Add($display)
    [void]$cbLock.Items.Add($display)
    if ($t.Id -eq $state.WallpaperTheme) { $cbWp.SelectedIndex = $i }
    if ($t.Id -eq $state.LockTheme) { $cbLock.SelectedIndex = $i }
}
if ($cbWp.SelectedIndex -lt 0 -and $cbWp.Items.Count -gt 0) { $cbWp.SelectedIndex = 0 }
if ($cbLock.SelectedIndex -lt 0 -and $cbLock.Items.Count -gt 0) { $cbLock.SelectedIndex = 0 }

$chkSync.Add_CheckedChanged({
    $cbLock.Enabled = -not $chkSync.Checked
    if ($chkSync.Checked) { $cbLock.SelectedIndex = $cbWp.SelectedIndex }
})
$cbWp.Add_SelectedIndexChanged({
    if ($chkSync.Checked) { $cbLock.SelectedIndex = $cbWp.SelectedIndex }
})

$lblMode = New-Object System.Windows.Forms.Label
$lblMode.Text = "桌面壁纸模式:"
$lblMode.Location = New-Object System.Drawing.Point(24, 198)
$lblMode.AutoSize = $true
$form.Controls.Add($lblMode)

$rbLive = New-Object System.Windows.Forms.RadioButton
$rbLive.Text = "动态视频 (Lively Wallpaper)"
$rbLive.Location = New-Object System.Drawing.Point(150, 196)
$rbLive.AutoSize = $true
$rbLive.Checked = ($state.DesktopMode -eq "live")
$form.Controls.Add($rbLive)

$rbStatic = New-Object System.Windows.Forms.RadioButton
$rbStatic.Text = "静态高清壁纸"
$rbStatic.Location = New-Object System.Drawing.Point(370, 196)
$rbStatic.AutoSize = $true
$rbStatic.Checked = ($state.DesktopMode -eq "static")
$form.Controls.Add($rbStatic)

$chkSaver = New-Object System.Windows.Forms.CheckBox
$chkSaver.Text = "启用视频屏保 (Lively.scr，空闲 5 分钟后播循环动画并锁屏)"
$chkSaver.Location = New-Object System.Drawing.Point(24, 234)
$chkSaver.AutoSize = $true
$chkSaver.Checked = [bool]$state.ScreensaverEnabled
$form.Controls.Add($chkSaver)

$chkIntro = New-Object System.Windows.Forms.CheckBox
$chkIntro.Text = "解锁后全屏播放开屏动画与声音 (按 Esc / 空格 / 点击跳过)"
$chkIntro.Location = New-Object System.Drawing.Point(24, 266)
$chkIntro.AutoSize = $true
$chkIntro.Checked = [bool]$state.UnlockIntro
$form.Controls.Add($chkIntro)

$chkBgm = New-Object System.Windows.Forms.CheckBox
$chkBgm.Text = "混音叠加主题背景音乐 (台词响起时自动轻压 BGM)"
$chkBgm.Location = New-Object System.Drawing.Point(24, 298)
$chkBgm.AutoSize = $true
$chkBgm.Checked = [bool]$state.BgmEnabled
$form.Controls.Add($chkBgm)

$lblVol = New-Object System.Windows.Forms.Label
$lblVol.Text = "总音量 ($($state.IntroVolume)%):"
$lblVol.Location = New-Object System.Drawing.Point(24, 338)
$lblVol.AutoSize = $true
$form.Controls.Add($lblVol)

$tbVol = New-Object System.Windows.Forms.TrackBar
$tbVol.Minimum = 0
$tbVol.Maximum = 100
$tbVol.TickFrequency = 10
$tbVol.Value = [int]$state.IntroVolume
$tbVol.Location = New-Object System.Drawing.Point(165, 332)
$tbVol.Size = New-Object System.Drawing.Size(335, 34)
$tbVol.Add_Scroll({ $lblVol.Text = "总音量 ($($tbVol.Value)%):" })
$form.Controls.Add($tbVol)

$lblBgmVol = New-Object System.Windows.Forms.Label
$lblBgmVol.Text = "BGM 占比 ($($state.BgmVolume)%):"
$lblBgmVol.Location = New-Object System.Drawing.Point(24, 380)
$lblBgmVol.AutoSize = $true
$form.Controls.Add($lblBgmVol)

$tbBgmVol = New-Object System.Windows.Forms.TrackBar
$tbBgmVol.Minimum = 0
$tbBgmVol.Maximum = 100
$tbBgmVol.TickFrequency = 10
$tbBgmVol.Value = [int]$state.BgmVolume
$tbBgmVol.Location = New-Object System.Drawing.Point(165, 374)
$tbBgmVol.Size = New-Object System.Drawing.Size(335, 34)
$tbBgmVol.Add_Scroll({ $lblBgmVol.Text = "BGM 占比 ($($tbBgmVol.Value)%):" })
$form.Controls.Add($tbBgmVol)

$statusLbl = New-Object System.Windows.Forms.Label
$statusLbl.Text = "就绪"
$statusLbl.ForeColor = $muted
$statusLbl.Location = New-Object System.Drawing.Point(24, 476)
$statusLbl.Size = New-Object System.Drawing.Size(480, 40)
$form.Controls.Add($statusLbl)

function Make-Btn([string]$Text, [int]$X, [int]$Y, [int]$W, [bool]$Primary = $false) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.Location = New-Object System.Drawing.Point($X, $Y)
    $b.Size = New-Object System.Drawing.Size($W, 38)
    $b.FlatStyle = "Flat"
    $b.FlatAppearance.BorderSize = 0
    if ($Primary) {
        $b.BackColor = $accent
        $b.ForeColor = $accentText
        $b.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 10, [System.Drawing.FontStyle]::Bold)
    } else {
        $b.BackColor = $surface
        $b.ForeColor = $fg
    }
    return $b
}

$btnApply = Make-Btn "应用设置" 24 422 108 $true
$btnNext  = Make-Btn "轮换下一套" 142 422 106 $false
$btnIntro = Make-Btn "试播动画" 258 422 112 $false
$btnLock  = Make-Btn "立即锁屏" 380 422 120 $false

$form.Controls.AddRange(@($btnApply, $btnNext, $btnIntro, $btnLock))

$btnApply.Add_Click({
    $btnApply.Enabled = $false
    $statusLbl.Text = "正在应用壁纸、锁屏与背景音乐设置..."
    $form.Refresh()
    try {
        $wpId = $themes[$cbWp.SelectedIndex].Id
        $lockId = if ($chkSync.Checked) { $wpId } else { $themes[$cbLock.SelectedIndex].Id }
        $mode = if ($rbLive.Checked) { "live" } else { "static" }

        $s = Get-AIWPState
        $s.WallpaperTheme = $wpId
        $s.LockTheme = $lockId
        $s.DesktopMode = $mode
        $s.ScreensaverEnabled = $chkSaver.Checked
        $s.UnlockIntro = $chkIntro.Checked
        $s.IntroVolume = [int]$tbVol.Value
        $s.BgmEnabled = $chkBgm.Checked
        $s.BgmVolume = [int]$tbBgmVol.Value
        Save-AIWPState $s

        $null = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cliScript apply 2>&1
        $statusLbl.ForeColor = [System.Drawing.Color]::FromArgb(166, 227, 161)
        $statusLbl.Text = "已应用: 桌面=$wpId ($mode), 锁屏/解锁=$lockId, BGM=$($chkBgm.Checked) ($($tbBgmVol.Value)%)"
    } catch {
        $statusLbl.ForeColor = [System.Drawing.Color]::FromArgb(243, 139, 168)
        $statusLbl.Text = "失败: $($_.Exception.Message)"
    } finally {
        $btnApply.Enabled = $true
    }
})

$btnNext.Add_Click({
    $nextIdx = ($cbWp.SelectedIndex + 1) % $themes.Count
    $cbWp.SelectedIndex = $nextIdx
    if ($chkSync.Checked) { $cbLock.SelectedIndex = $nextIdx }
    $btnApply.PerformClick()
})

$btnIntro.Add_Click({
    $lockId = if ($chkSync.Checked) { $themes[$cbWp.SelectedIndex].Id } else { $themes[$cbLock.SelectedIndex].Id }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cliScript intro $lockId | Out-Null
})

$btnLock.Add_Click({
    & rundll32.exe user32.dll,LockWorkStation
})

[void]$form.ShowDialog()
