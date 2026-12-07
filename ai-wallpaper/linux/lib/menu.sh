#!/usr/bin/env bash
# Interactive rofi menu for switching AI wallpaper & lockscreen themes on i3.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/config.sh"

CLI="$HOME/.local/bin/ai-wallpaper"
export DISPLAY="${DISPLAY:-:0}"

aiwp_load_state

theme_label() {
    aiwp_load_theme_meta "$1"
    printf '%s · %s' "$THEME_LABEL" "$THEME_DESC"
}

choose_theme() {
    local prompt="$1"
    local current="$2"
    local lines="" id mark
    while IFS= read -r id; do
        aiwp_load_theme_meta "$id"
        mark="  "
        [ "$id" = "$current" ] && mark="● "
        lines+="${mark}${THEME_LABEL} · ${THEME_DESC} [${THEME_ID}]"$'\n'
    done < <(aiwp_list_theme_ids)

    local choice
    choice=$(printf '%s' "$lines" | rofi -dmenu -i -p "$prompt") || return 1
    printf '%s\n' "$choice" | sed -n 's/.*\[\([^]]*\)\]$/\1/p'
}

wp_name="$(theme_label "$WALLPAPER_THEME")"
lock_name="$(theme_label "$LOCK_THEME")"
mode_label="动态视频 (xsecurelock + mpv)"
[ "$LOCK_MODE" = "static" ] && mode_label="静态画面 (i3lock)"
kitty_label="开启 (tint=$KITTY_BG_TINT)"
[ "$KITTY_BG_ENABLED" = "0" ] && kitty_label="关闭"
intro_label="开启 (总音量=${INTRO_VOLUME}%)"
[ "$UNLOCK_INTRO" = "0" ] && intro_label="关闭"
bgm_label="开启 (${BGM_VOLUME}%)"
[ "$BGM_ENABLED" = "0" ] && bgm_label="关闭"

main_choice=$(
    cat <<EOF | rofi -dmenu -i -p "AI Wallpaper"
切换壁纸 + 锁屏  [当前: $wp_name]
仅切换桌面壁纸    [当前: $wp_name]
仅切换锁屏主题    [当前: $lock_name]
切换锁屏模式      [当前: $mode_label]
切换终端同步背景  [当前: $kitty_label]
切换解锁开屏动画  [当前: $intro_label]
切换背景音乐混音  [当前: $bgm_label]
试播当前开屏动画与音乐
轮换下一套主题
立即锁屏
EOF
) || exit 0

case "$main_choice" in
    "切换壁纸 + 锁屏"*)
        picked=$(choose_theme "选择壁纸 + 锁屏主题" "$WALLPAPER_THEME") || exit 0
        [ -n "$picked" ] && "$CLI" set "$picked"
        ;;
    "仅切换桌面壁纸"*)
        picked=$(choose_theme "选择桌面壁纸" "$WALLPAPER_THEME") || exit 0
        [ -n "$picked" ] && "$CLI" wallpaper "$picked"
        ;;
    "仅切换锁屏主题"*)
        picked=$(choose_theme "选择锁屏主题" "$LOCK_THEME") || exit 0
        [ -n "$picked" ] && "$CLI" lock-theme "$picked"
        ;;
    "切换锁屏模式"*)
        if [ "$LOCK_MODE" = "video" ]; then
            "$CLI" lock-mode static
        else
            "$CLI" lock-mode video
        fi
        ;;
    "切换终端同步背景"*)
        if [ "$KITTY_BG_ENABLED" = "1" ]; then
            "$CLI" kitty-bg off
        else
            "$CLI" kitty-bg on
        fi
        ;;
    "切换解锁开屏动画"*)
        if [ "$UNLOCK_INTRO" = "1" ]; then
            "$CLI" unlock-intro off
        else
            "$CLI" unlock-intro on
        fi
        ;;
    "切换背景音乐混音"*)
        if [ "$BGM_ENABLED" = "1" ]; then
            "$CLI" bgm off
        else
            "$CLI" bgm on
        fi
        ;;
    "试播当前开屏动画与音乐"*)
        "$CLI" intro
        ;;
    "轮换下一套主题"*)
        "$CLI" next
        ;;
    "立即锁屏"*)
        "$CLI" lock
        ;;
esac
