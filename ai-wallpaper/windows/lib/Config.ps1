# Theme discovery (from themes\*\meta.env) and persistent state management.

$Script:AIWP_ROOT = Split-Path -Parent $PSScriptRoot
$Script:AIWP_THEMES_DIR = Join-Path $Script:AIWP_ROOT "themes"
$Script:AIWP_STATE_FILE = Join-Path $Script:AIWP_ROOT "state.json"

function Find-AIWPThemeBgm([string]$ThemeDir) {
    foreach ($ext in @("mp3", "flac", "ogg", "wav", "m4a")) {
        $cand = Join-Path $ThemeDir ("bgm." + $ext)
        if (Test-Path $cand) { return $cand }
    }
    return $null
}

function Get-AIWPThemes {
    $list = @()
    if (-not (Test-Path $Script:AIWP_THEMES_DIR)) { return $list }
    foreach ($dir in (Get-ChildItem -Path $Script:AIWP_THEMES_DIR -Directory | Sort-Object Name)) {
        $metaPath = Join-Path $dir.FullName "meta.env"
        if (-not (Test-Path $metaPath)) { continue }
        $kv = @{}
        foreach ($line in (Get-Content -Path $metaPath -Encoding UTF8)) {
            if ($line -match '^\s*([A-Z0-9_]+)\s*=\s*"?(.*?)"?\s*$') {
                $kv[$Matches[1]] = $Matches[2]
            }
        }
        $id = if ($kv.ContainsKey("THEME_ID") -and $kv["THEME_ID"]) { $kv["THEME_ID"] } else { $dir.Name }
        $aliases = @()
        if ($kv.ContainsKey("THEME_ALIASES") -and $kv["THEME_ALIASES"]) {
            $aliases = $kv["THEME_ALIASES"].ToLowerInvariant() -split '\s+'
        }
        $hiFrame = Join-Path $dir.FullName "frame-2560x1440.png"
        $baseFrame = Join-Path $dir.FullName "frame.png"
        $framePath = if (Test-Path $hiFrame) { $hiFrame } else { $baseFrame }
        $list += [PSCustomObject]@{
            Id      = $id
            Label   = if ($kv.ContainsKey("THEME_LABEL")) { $kv["THEME_LABEL"] } else { $id }
            Desc    = if ($kv.ContainsKey("THEME_DESC")) { $kv["THEME_DESC"] } else { "" }
            Author  = if ($kv.ContainsKey("THEME_AUTHOR") -and $kv["THEME_AUTHOR"]) { $kv["THEME_AUTHOR"] } else { "wynneceles" }
            Source  = if ($kv.ContainsKey("THEME_SOURCE") -and $kv["THEME_SOURCE"]) { $kv["THEME_SOURCE"] } else { "https://github.com/wynneceles/ai-boot-animations" }
            Aliases = $aliases
            Dir     = $dir.FullName
            Video   = (Join-Path $dir.FullName "loop.mp4")
            Intro   = (Join-Path $dir.FullName "intro.mp4")
            Bgm     = (Find-AIWPThemeBgm $dir.FullName)
            Frame   = $framePath
        }
    }
    return $list
}

function Resolve-AIWPTheme([string]$Query) {
    if (-not $Query) { return $null }
    $q = $Query.Trim().ToLowerInvariant()
    foreach ($t in (Get-AIWPThemes)) {
        if ($t.Id.ToLowerInvariant() -eq $q -or $t.Aliases -contains $q) {
            return $t
        }
    }
    return $null
}

function Get-AIWPState {
    $themes = Get-AIWPThemes
    $defaultId = if ($themes.Count -gt 0) { $themes[0].Id } else { "antigravity" }
    $state = [PSCustomObject]@{
        WallpaperTheme     = $defaultId
        LockTheme          = $defaultId
        DesktopMode        = "live"
        ScreensaverEnabled = $false
        UnlockIntro        = $true
        IntroVolume        = 80
        BgmEnabled         = $true
        BgmVolume          = 85
    }
    if (Test-Path $Script:AIWP_STATE_FILE) {
        try {
            $loaded = Get-Content -Path $Script:AIWP_STATE_FILE -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($loaded.WallpaperTheme -and (Resolve-AIWPTheme $loaded.WallpaperTheme)) {
                $state.WallpaperTheme = (Resolve-AIWPTheme $loaded.WallpaperTheme).Id
            }
            if ($loaded.LockTheme -and (Resolve-AIWPTheme $loaded.LockTheme)) {
                $state.LockTheme = (Resolve-AIWPTheme $loaded.LockTheme).Id
            }
            if ($loaded.DesktopMode -in @("live", "static")) {
                $state.DesktopMode = $loaded.DesktopMode
            }
            if ($null -ne $loaded.ScreensaverEnabled) {
                $state.ScreensaverEnabled = [bool]$loaded.ScreensaverEnabled
            }
            if ($null -ne $loaded.UnlockIntro) {
                $state.UnlockIntro = [bool]$loaded.UnlockIntro
            }
            if ($null -ne $loaded.IntroVolume) {
                $v = [int]$loaded.IntroVolume
                $state.IntroVolume = [Math]::Min(100, [Math]::Max(0, $v))
            }
            if ($null -ne $loaded.BgmEnabled) {
                $state.BgmEnabled = [bool]$loaded.BgmEnabled
            }
            if ($null -ne $loaded.BgmVolume) {
                $bv = [int]$loaded.BgmVolume
                $state.BgmVolume = [Math]::Min(100, [Math]::Max(0, $bv))
            }
        } catch {
            # Keep safe defaults if state.json is corrupt
        }
    }
    return $state
}

function Save-AIWPState($State) {
    $json = $State | ConvertTo-Json -Depth 4
    Set-Content -Path $Script:AIWP_STATE_FILE -Value $json -Encoding UTF8
}
