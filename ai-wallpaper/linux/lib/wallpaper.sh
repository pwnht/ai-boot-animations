#!/usr/bin/env bash
# Desktop wallpaper application (feh) + stable symlinks + LightDM greeter background sync.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/config.sh"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/kitty.sh"

aiwp_sync_links() {
    aiwp_load_state
    local wp_img lock_img lock_vid
    wp_img="$(aiwp_theme_frame "$WALLPAPER_THEME")"
    lock_img="$(aiwp_theme_frame "$LOCK_THEME")"
    lock_vid="$(aiwp_theme_video "$LOCK_THEME")"

    ln -sfn "$wp_img" "$AIWP_SHARE_DIR/current-wallpaper.png"
    ln -sfn "$lock_img" "$AIWP_SHARE_DIR/current-lock.png"
    ln -sfn "$lock_vid" "$AIWP_SHARE_DIR/current-lock.mp4"

    # Keep LightDM greeter background synced when directory is writable by user
    local greeter_dir
    greeter_dir="$(dirname "$AIWP_GREETER_IMG")"
    if [ -d "$greeter_dir" ] && [ -w "$greeter_dir" ]; then
        local tmp_file="$greeter_dir/.greeter.png.tmp.$$"
        cp -f "$lock_img" "$tmp_file"
        chmod 0644 "$tmp_file"
        mv -f "$tmp_file" "$AIWP_GREETER_IMG"
    fi
}

aiwp_apply_wallpaper() {
    aiwp_sync_links
    local wp_img
    wp_img="$(aiwp_theme_frame "$WALLPAPER_THEME")"
    if [ ! -f "$wp_img" ]; then
        echo "ai-wallpaper: missing image $wp_img" >&2
        return 1
    fi
    DISPLAY="${DISPLAY:-:0}" feh --no-fehbg --bg-fill "$wp_img"
    aiwp_sync_kitty
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    aiwp_apply_wallpaper
fi
