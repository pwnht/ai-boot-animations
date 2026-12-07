#!/usr/bin/env bash
# xsecurelock per-monitor saver script: plays the selected lockscreen loop.mp4 seamlessly via mpv.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/config.sh"

aiwp_load_state
VIDEO_PATH="$(aiwp_theme_video "$LOCK_THEME")"

if [ ! -f "$VIDEO_PATH" ]; then
    exec /usr/libexec/xsecurelock/saver_blank
fi

# Unset software OpenGL override (used by kitty in ~/.xprofile) so mpv uses Pi 5 V3D + DRM HEVC decoder.
unset LIBGL_ALWAYS_SOFTWARE

exec /usr/bin/mpv \
    --no-config \
    --no-input-terminal \
    --no-input-default-bindings \
    --no-input-cursor \
    --input-vo-keyboard=no \
    --no-osc \
    --no-osd-bar \
    --really-quiet \
    --no-stop-screensaver \
    --no-audio \
    --loop-file=inf \
    --panscan=1.0 \
    --vo=gpu \
    --gpu-context=x11egl \
    --hwdec=drm-copy \
    --wid="${XSCREENSAVER_WINDOW}" \
    "$VIDEO_PATH"
