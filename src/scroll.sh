#!/usr/bin/env bash
# Plugin integration layer
# Handles tmux configuration, scroll distance calculation, and calls animator

source "$(dirname "$0")/config.sh"

DIRECTION=$1
SCROLL_TYPE=$2

# Target pane: where the binding fired (mouse pane for wheel events, active
# pane for keyboard). tmux exports TMUX_PANE for run-shell -b bindings.
TARGET_PANE="${TMUX_PANE:-}"
TARGET_ARG=()
[ -n "$TARGET_PANE" ] && TARGET_ARG=(-t "$TARGET_PANE")

read -r PANE_HEIGHT STREAMING_OUTPUT <<< "$(tmux display-message "${TARGET_ARG[@]}" -p \
    '#{pane_height} #{?@smooth-scroll-refresh,1,0}')"

case "$SCROLL_TYPE" in
    halfpage)
        LINES="$(config__halfpage_lines "$PANE_HEIGHT")"
        ;;
    fullpage)
        LINES="$(config__fullpage_lines "$PANE_HEIGHT")"
        ;;
    normal)
        LINES="$(config__normal_lines)"
        ;;
    small)
        LINES=1
        ;;
    *)
        LINES="$SCROLL_TYPE"
        ;;
esac

# Base delay per line: 0-100 maps to 1000µs - 10000µs linearly
BASE_DELAY=$((1000 + $(config__speed) * 90))

REFRESH=()
if [ "$STREAMING_OUTPUT" = 1 ]; then
    REFRESH=(set-hook -R "${TARGET_ARG[@]}" @smooth-scroll-refresh \;)
    if [ "$DIRECTION" = "down" ]; then
        tmux "${REFRESH[@]}" send-keys "${TARGET_ARG[@]}" -X scroll-exit-off
    fi
fi

# Delegate to pure animator
"$SRC_DIR/animate.sh" "$DIRECTION" "$LINES" "$BASE_DELAY" "$(config__easing_mode)" "$TARGET_PANE"

# Refresh and check the bottom in the same tmux command queue.
if [ "$DIRECTION" = "down" ] && [ "$(config__exit_copy_mode_at_bottom)" = "true" ]; then
    tmux "${REFRESH[@]}" if-shell -F "${TARGET_ARG[@]}" \
        '#{&&:#{==:#{scroll_position},0},#{==:#{selection_start_x},}}' \
        "send-keys ${TARGET_ARG[*]} -X cancel"
elif [ "$STREAMING_OUTPUT" = 1 ]; then
    tmux "${REFRESH[@]}"
fi
