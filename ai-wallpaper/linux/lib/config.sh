#!/usr/bin/env bash
# Theme registry (discovered dynamically from themes/*/meta.env) and persistent state helpers.

AIWP_SHARE_DIR="${AIWP_SHARE_DIR:-$HOME/.local/share/ai-wallpaper}"
AIWP_THEMES_DIR="$AIWP_SHARE_DIR/themes"
AIWP_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/ai-wallpaper"
AIWP_STATE_FILE="$AIWP_CONFIG_DIR/state.env"
AIWP_GREETER_IMG="/usr/local/share/ai-wallpaper/greeter.png"

# Default state when state.env does not yet exist
WALLPAPER_THEME="antigravity"
LOCK_THEME="antigravity"
LOCK_MODE="video"
KITTY_BG_ENABLED="1"
KITTY_BG_TINT="0.78"
KITTY_BG_LAYOUT="centered"
UNLOCK_INTRO="1"
INTRO_VOLUME="80"
BGM_ENABLED="1"
BGM_VOLUME="85"

aiwp_list_theme_ids() {
    local meta
    for meta in "$AIWP_THEMES_DIR"/*/meta.env; do
        [ -f "$meta" ] || continue
        basename "$(dirname "$meta")"
    done | sort
}

aiwp_load_theme_meta() {
    local id="$1"
    local meta="$AIWP_THEMES_DIR/$id/meta.env"
    if [ ! -f "$meta" ]; then
        return 1
    fi
    THEME_ID=""
    THEME_LABEL=""
    THEME_DESC=""
    THEME_ALIASES=""
    # shellcheck source=/dev/null
    . "$meta"
}

aiwp_resolve_theme() {
    local query
    query=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    local id alias_word
    while IFS= read -r id; do
        aiwp_load_theme_meta "$id" || continue
        if [ "$query" = "$THEME_ID" ]; then
            printf '%s\n' "$THEME_ID"
            return 0
        fi
        for alias_word in $THEME_ALIASES; do
            if [ "$query" = "$alias_word" ]; then
                printf '%s\n' "$THEME_ID"
                return 0
            fi
        done
    done < <(aiwp_list_theme_ids)
    return 1
}

aiwp_theme_frame() {
    local id="$1"
    local hi="$AIWP_THEMES_DIR/$id/frame-2560x1440.png"
    local base="$AIWP_THEMES_DIR/$id/frame.png"
    if [ -f "$hi" ]; then
        printf '%s\n' "$hi"
    else
        printf '%s\n' "$base"
    fi
}

aiwp_theme_video() {
    local id="$1"
    printf '%s\n' "$AIWP_THEMES_DIR/$id/loop.mp4"
}

aiwp_theme_intro() {
    local id="$1"
    printf '%s\n' "$AIWP_THEMES_DIR/$id/intro.mp4"
}

aiwp_theme_bgm() {
    local id="$1"
    local f
    for f in "$AIWP_THEMES_DIR/$id"/bgm.mp3 "$AIWP_THEMES_DIR/$id"/bgm.flac "$AIWP_THEMES_DIR/$id"/bgm.ogg "$AIWP_THEMES_DIR/$id"/bgm.wav "$AIWP_THEMES_DIR/$id"/bgm.m4a; do
        if [ -f "$f" ]; then
            printf '%s\n' "$f"
            return 0
        fi
    done
    return 0
}

aiwp_load_state() {
    if [ -f "$AIWP_STATE_FILE" ]; then
        # shellcheck source=/dev/null
        . "$AIWP_STATE_FILE"
    fi
    # Ensure saved themes still exist; fallback to first available
    local first_id
    first_id=$(aiwp_list_theme_ids | head -n 1)
    [ -d "$AIWP_THEMES_DIR/$WALLPAPER_THEME" ] || WALLPAPER_THEME="$first_id"
    [ -d "$AIWP_THEMES_DIR/$LOCK_THEME" ] || LOCK_THEME="$first_id"
    case "$LOCK_MODE" in
        video|static) ;;
        *) LOCK_MODE="video" ;;
    esac
    case "$KITTY_BG_ENABLED" in
        0|1) ;;
        *) KITTY_BG_ENABLED="1" ;;
    esac
    case "$KITTY_BG_LAYOUT" in
        centered|scaled|tiled|mirror-tiled|clamped) ;;
        *) KITTY_BG_LAYOUT="centered" ;;
    esac
    case "$UNLOCK_INTRO" in
        0|1) ;;
        *) UNLOCK_INTRO="1" ;;
    esac
    case "$INTRO_VOLUME" in
        ''|*[!0-9]*) INTRO_VOLUME="80" ;;
        *) [ "$INTRO_VOLUME" -le 100 ] || INTRO_VOLUME="100" ;;
    esac
    case "$BGM_ENABLED" in
        0|1) ;;
        *) BGM_ENABLED="1" ;;
    esac
    case "$BGM_VOLUME" in
        ''|*[!0-9]*) BGM_VOLUME="85" ;;
        *) [ "$BGM_VOLUME" -le 100 ] || BGM_VOLUME="100" ;;
    esac
}

aiwp_save_state() {
    mkdir -p "$AIWP_CONFIG_DIR"
    cat > "$AIWP_STATE_FILE" <<EOF
WALLPAPER_THEME="$WALLPAPER_THEME"
LOCK_THEME="$LOCK_THEME"
LOCK_MODE="$LOCK_MODE"
KITTY_BG_ENABLED="$KITTY_BG_ENABLED"
KITTY_BG_TINT="$KITTY_BG_TINT"
KITTY_BG_LAYOUT="$KITTY_BG_LAYOUT"
UNLOCK_INTRO="$UNLOCK_INTRO"
INTRO_VOLUME="$INTRO_VOLUME"
BGM_ENABLED="$BGM_ENABLED"
BGM_VOLUME="$BGM_VOLUME"
EOF
}

aiwp_notify() {
    if command -v notify-send >/dev/null 2>&1; then
        DISPLAY="${DISPLAY:-:0}" notify-send -t 2500 "AI Wallpaper" "$1" 2>/dev/null || true
    fi
}
