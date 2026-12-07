#!/usr/bin/env bash
# One-click installer for AI Wallpaper (Linux X11 / i3 / Raspberry Pi 5).
# Static desktop wallpaper (feh) + kitty terminal bg sync + xsecurelock video lockscreen + zero-flash unlock intro & BGM.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AIWP_ROOT_SRC="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$AIWP_ROOT_SRC/.." && pwd)"
THEMES_OVERLAY="$AIWP_ROOT_SRC/themes"

BIN_DIR="$HOME/.local/bin"
SHARE_DIR="$HOME/.local/share/ai-wallpaper"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ai-wallpaper"
THEME="antigravity"
USE_ORIG_DEEPSEEK="0"

while [ $# -gt 0 ]; do
    case "$1" in
        --theme)
            THEME="${2:-antigravity}"
            shift 2
            ;;
        --orig-deepseek)
            USE_ORIG_DEEPSEEK="1"
            shift
            ;;
        -h|--help)
            echo "用法: ./install.sh [--theme antigravity|claude|codex|deepseek] [--orig-deepseek]"
            exit 0
            ;;
        *)
            echo "未知参数: $1" >&2
            exit 2
            ;;
    esac
done

echo "=== AI Wallpaper Linux (X11/i3) 安装程序 ==="

# 1. Dependency check
missing=()
for cmd in mpv feh; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if [ ${#missing[@]} -gt 0 ]; then
    echo "缺少基础依赖: ${missing[*]}"
    echo "Debian/Ubuntu/Raspberry Pi OS 请先运行:"
    echo "  sudo apt update && sudo apt install -y feh mpv xsecurelock python3-xlib"
    exit 1
fi
if ! command -v xsecurelock >/dev/null 2>&1; then
    echo "提示: 未检测到 xsecurelock（动态视频锁屏需要），可运行: sudo apt install -y xsecurelock"
fi

# 2. Install CLI and library scripts
mkdir -p "$BIN_DIR" "$SHARE_DIR/lib" "$SHARE_DIR/themes" "$CONFIG_DIR"
install -m 0755 "$SCRIPT_DIR/bin/ai-wallpaper" "$BIN_DIR/ai-wallpaper"
for f in "$SCRIPT_DIR/lib/"*; do
    [ -f "$f" ] || continue
    case "$f" in
        *.sh|*.py) install -m 0755 "$f" "$SHARE_DIR/lib/$(basename "$f")" ;;
        *)         install -m 0644 "$f" "$SHARE_DIR/lib/$(basename "$f")" ;;
    esac
done

# 3. Assemble 4 themes from upstream assets + overlay BGM/frames/DeepSeek DSH
for id in antigravity claude codex deepseek; do
    dst="$SHARE_DIR/themes/$id"
    overlay="$THEMES_OVERLAY/$id"
    upstream="$REPO_ROOT/$id/assets"
    mkdir -p "$dst"

    if [ "$id" = "deepseek" ] && [ "$USE_ORIG_DEEPSEEK" = "0" ] && [ -f "$overlay/intro.mp4" ]; then
        rm -f "$dst"/bgm.* "$dst/BGM-LICENSE.txt" "$dst/LICENSE.md"
        cp -f "$overlay/"* "$dst/"
    else
        for vf in intro.mp4 loop.mp4 LICENSE.md; do
            [ -f "$upstream/$vf" ] && cp -f "$upstream/$vf" "$dst/$vf"
        done
        if [ -d "$overlay" ]; then
            for ov in "$overlay/"*; do
                [ -f "$ov" ] || continue
                bn="$(basename "$ov")"
                if [ "$id" = "deepseek" ] && [ "$USE_ORIG_DEEPSEEK" = "1" ]; then
                    case "$bn" in intro.mp4|loop.mp4|SOURCE.txt) continue ;; esac
                fi
                cp -f "$ov" "$dst/$bn"
            done
        fi
    fi
    echo "已部署主题: $id"
done

# 4. Initialize state.env if absent
if [ ! -f "$CONFIG_DIR/state.env" ]; then
    cat > "$CONFIG_DIR/state.env" <<EOF
WALLPAPER_THEME="$THEME"
LOCK_THEME="$THEME"
LOCK_MODE="video"
KITTY_BG_ENABLED="1"
KITTY_BG_TINT="0.78"
KITTY_BG_LAYOUT="centered"
UNLOCK_INTRO="1"
INTRO_VOLUME="80"
BGM_ENABLED="1"
BGM_VOLUME="85"
EOF
fi

# 5. Apply desktop wallpaper if DISPLAY is available
if [ -n "${DISPLAY:-}" ]; then
    "$BIN_DIR/ai-wallpaper" set "$THEME" || true
fi

cat <<'EOF'

安装完成！常用命令:
  ai-wallpaper list               # 查看全部 4 套主题
  ai-wallpaper set deepseek       # 切换壁纸与锁屏主题
  ai-wallpaper intro              # 立即全屏试播解锁动画与配乐 (Esc/空格跳过)
  ai-wallpaper bgm-volume 85      # 调节背景音乐音量 (0~100)
  ai-wallpaper lock               # 立即动态锁屏 (解锁后自动播放开屏动画)

可选集成 (按需手动加入配置):
  - i3 (~/.config/i3/config):
      bindsym Control+Mod1+w exec --no-startup-id ~/.local/bin/ai-wallpaper menu
      bindsym Control+Mod1+l exec --no-startup-id ~/.local/bin/ai-wallpaper lock
      for_window [instance="ai-wallpaper-intro"] floating enable, fullscreen enable
  - kitty (~/.config/kitty/kitty.conf):
      include ai-wallpaper.conf
EOF
