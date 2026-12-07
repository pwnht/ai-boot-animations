#!/usr/bin/env bash
# Fullscreen unlock intro animation + voice/SFX + ducked BGM player for Raspberry Pi 5.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/config.sh"

aiwp_load_state

theme_id="${1:-$LOCK_THEME}"
if resolved="$(aiwp_resolve_theme "$theme_id" 2>/dev/null)"; then
    theme_id="$resolved"
fi

VIDEO_PATH="$(aiwp_theme_intro "$theme_id")"
if [ ! -f "$VIDEO_PATH" ]; then
    echo "ai-wallpaper: missing intro video $VIDEO_PATH" >&2
    exit 1
fi

export DISPLAY="${DISPLAY:-:0}"

# Avoid overlapping two intro animations at once
if pgrep -u "$USER" -f "x11-name=ai-wallpaper-intro" >/dev/null 2>&1; then
    exit 0
fi

# Unset software GL override (used by kitty) so Pi 5 uses V3D OpenGL + DRM HEVC hardware decode.
unset LIBGL_ALWAYS_SOFTWARE

mpv_bgm_args=()
BGM_PATH="$(aiwp_theme_bgm "$theme_id")"
if [ "${BGM_ENABLED:-1}" = "1" ] && [ "${BGM_VOLUME:-45}" -gt 0 ] && [ -n "$BGM_PATH" ] && [ -f "$BGM_PATH" ]; then
    bgm_gain="$(awk -v v="${BGM_VOLUME:-45}" 'BEGIN{printf "%.3f", v/100.0}')"
    lavfi="[aid1]aresample=48000,aformat=channel_layouts=stereo,asplit[voice_out][voice_sc];"
    lavfi+="[aid2]aresample=48000,aformat=channel_layouts=stereo,volume=${bgm_gain}[bgm_lvl];"
    lavfi+="[bgm_lvl][voice_sc]sidechaincompress=threshold=0.04:ratio=3:attack=30:release=400[bgm_duck];"
    lavfi+="[voice_out][bgm_duck]amix=inputs=2:duration=first:dropout_transition=2:normalize=0[ao]"
    mpv_bgm_args+=(--audio-file="$BGM_PATH" --lavfi-complex="$lavfi")
fi

exec /usr/bin/mpv \
    --no-config \
    --no-input-terminal \
    --no-input-default-bindings \
    --input-conf="$SCRIPT_DIR/intro-input.conf" \
    --no-osc \
    --no-osd-bar \
    --really-quiet \
    --fs \
    --ontop \
    --no-border \
    --cursor-autohide=always \
    --panscan=1.0 \
    --keep-open=no \
    --x11-name=ai-wallpaper-intro \
    --vo=gpu \
    --gpu-context=x11egl \
    --hwdec=drm-copy \
    --ao=pipewire,pulse,alsa \
    --volume="${INTRO_VOLUME:-80}" \
    "${mpv_bgm_args[@]}" \
    "$VIDEO_PATH"
