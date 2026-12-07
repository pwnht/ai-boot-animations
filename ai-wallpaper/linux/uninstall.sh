#!/usr/bin/env bash
# Uninstaller for AI Wallpaper (Linux X11 / i3).
set -euo pipefail

echo "=== AI Wallpaper Linux 卸载程序 ==="
rm -f "$HOME/.local/bin/ai-wallpaper"
rm -rf "$HOME/.local/share/ai-wallpaper"
rm -rf "${XDG_CONFIG_HOME:-$HOME/.config}/ai-wallpaper"
rm -f "$HOME/.config/kitty/ai-wallpaper.conf"
echo "已移除 ~/.local/bin/ai-wallpaper、~/.local/share/ai-wallpaper 与配置文件。"
echo "如曾手动配置 i3 / kitty / LightDM 引用，请按需清理对应配置行。"
