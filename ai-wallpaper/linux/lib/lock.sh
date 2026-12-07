#!/usr/bin/env bash
# Lock screen launcher: xsecurelock + mpv video saver (default) or i3lock static fallback,
# with zero-flash X11 curtain staging and fullscreen intro.mp4 + BGM playback upon unlock.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$SCRIPT_DIR/config.sh"

aiwp_load_state
export DISPLAY="${DISPLAY:-:0}"

# Avoid stacking multiple lockers
if pgrep -u "$USER" -x xsecurelock >/dev/null 2>&1 || pgrep -u "$USER" -x i3lock >/dev/null 2>&1; then
    exit 0
fi

close_sleep_fd() {
    if [ -n "${XSS_SLEEP_LOCK_FD:-}" ]; then
        eval "exec ${XSS_SLEEP_LOCK_FD}<&-" 2>/dev/null || true
    fi
}

curtain_pid=""
cleanup_curtain() {
    if [ -n "$curtain_pid" ] && kill -0 "$curtain_pid" 2>/dev/null; then
        kill "$curtain_pid" 2>/dev/null || true
    fi
}
trap cleanup_curtain EXIT INT TERM

stage_curtain_under_locker() {
    if [ "$UNLOCK_INTRO" = "1" ] && [ -x "$SCRIPT_DIR/curtain.py" ]; then
        (
            sleep 0.5
            exec "$SCRIPT_DIR/curtain.py"
        ) >/dev/null 2>&1 &
        curtain_pid=$!
    fi
}

lock_rc=0
if [ "$LOCK_MODE" = "video" ] && command -v xsecurelock >/dev/null 2>&1 && command -v mpv >/dev/null 2>&1; then
    export XSECURELOCK_SAVER="$SCRIPT_DIR/xsecurelock-saver.sh"
    export XSECURELOCK_AUTH_BACKGROUND_COLOR="#1e1e2e"
    export XSECURELOCK_AUTH_FOREGROUND_COLOR="#cdd6f4"
    export XSECURELOCK_AUTH_WARNING_COLOR="#f38ba8"
    export XSECURELOCK_FONT="JetBrains Mono:size=13"
    export XSECURELOCK_SHOW_DATETIME=1
    export XSECURELOCK_SHOW_USERNAME=1
    export XSECURELOCK_SHOW_HOSTNAME=1
    export XSECURELOCK_PASSWORD_PROMPT="asterisks"
    export XSECURELOCK_DISCARD_FIRST_KEYPRESS=0
    export XSECURELOCK_BLANK_TIMEOUT=300
    export XSECURELOCK_BLANK_DPMS_STATE="off"

    stage_curtain_under_locker
    if [ -n "${XSS_SLEEP_LOCK_FD:-}" ]; then
        xsecurelock &
        locker_pid=$!
        sleep 0.5
        close_sleep_fd
        wait "$locker_pid" || lock_rc=$?
    else
        xsecurelock || lock_rc=$?
    fi
else
    LOCK_IMG="$(aiwp_theme_frame "$LOCK_THEME")"
    stage_curtain_under_locker
    if [ -n "${XSS_SLEEP_LOCK_FD:-}" ]; then
        i3lock -n -e -f -t -c 1e1e2e -i "$LOCK_IMG" &
        locker_pid=$!
        sleep 0.5
        close_sleep_fd
        wait "$locker_pid" || lock_rc=$?
    else
        i3lock -n -e -f -t -c 1e1e2e -i "$LOCK_IMG" || lock_rc=$?
    fi
fi

# Re-read state in case theme changed while locked
aiwp_load_state
if [ "$lock_rc" -eq 0 ] && [ "$UNLOCK_INTRO" = "1" ] && [ -x "$SCRIPT_DIR/intro.sh" ]; then
    # Start intro animation immediately while curtain covers desktop; signal curtain to release once mpv maps
    nohup "$SCRIPT_DIR/intro.sh" "$LOCK_THEME" >/dev/null 2>&1 &
    if [ -n "$curtain_pid" ] && kill -0 "$curtain_pid" 2>/dev/null; then
        kill -USR1 "$curtain_pid" 2>/dev/null || true
        # Detach trap so curtain finishes its 0.2s handoff cleanly after lock.sh exits
        trap - EXIT INT TERM
        curtain_pid=""
    fi
else
    cleanup_curtain
fi

exit "$lock_rc"
