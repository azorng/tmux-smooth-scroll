#!/usr/bin/env bash
set -euo pipefail

plugin=$(cd "$(dirname "$0")/.." && pwd)
directory=$(mktemp -d)
trap 'rm -rf "$directory"' EXIT
unset TMUX TMUX_PANE
export TMUX_TMPDIR="$directory"

test_tmux() {
    tmux -S "$directory/s" -f /dev/null "$@"
}

expect() {
    local format=$1 expected=$2 actual attempt
    for ((attempt = 0; attempt < 100; attempt++)); do
        actual=$(test_tmux display-message -p -t "$TMUX_PANE" "$format")
        if [ "$actual" = "$expected" ]; then return; fi
        sleep 0.02
    done
    printf 'Expected %s to be "%s", got "%s"\n' "$format" "$expected" "$actual" >&2
    exit 1
}

write_lines() {
    local i last=$2
    for ((i = $1; i <= last; i++)); do printf 'line %02d\n' "$i"; done >&3
    expect '#{cursor_y}|#{history_size}' "$((last < 10 ? last : 9))|$((last < 10 ? 0 : last - 9))"
}

scroll() {
    "$plugin/src/scroll.sh" "$@"
}

mkfifo "$directory/output"
exec 3<>"$directory/output"
test_tmux new-session -d -x 80 -y 10 "exec cat '$directory/output'"
trap 'test_tmux kill-server; rm -rf "$directory"' EXIT
TMUX=$(test_tmux display-message -p '#{socket_path},#{pid},0')
TMUX_PANE=$(test_tmux display-message -p '#{pane_id}')
export TMUX TMUX_PANE
test_tmux set-option -gw mode-keys vi \; set-option -g @smooth-scroll-speed 0
test_tmux split-window -hd 'sleep 120'
write_lines 1 3
"$plugin/smooth-scroll.tmux"
test_tmux copy-mode -t "$TMUX_PANE"
expect '#{refresh_active}' 0
test_tmux send-keys -t "$TMUX_PANE" -X cancel

test_tmux set-option -g @smooth-scroll-streaming-output true
"$plugin/smooth-scroll.tmux"
test_tmux copy-mode -t "$TMUX_PANE"
expect '#{refresh_active}' 1
write_lines 4 6
expect '#{copy_cursor_line}' 'line 04'
write_lines 7 19
expect '#{scroll_position}|#{copy_cursor_line}' '10|line 04'
scroll down 5
scroll up 3
write_lines 20 24
scroll down 3
expect '#{scroll_position}' 10
scroll down 9
expect '#{scroll_position}' 1
scroll down 1
expect '#{pane_in_mode}' 0

test_tmux copy-mode -et "$TMUX_PANE"
write_lines 25 36
scroll down 2
expect '#{scroll_position}|#{copy_cursor_line}' '10|line 25'
test_tmux send-keys -t "$TMUX_PANE" -X begin-selection
write_lines 37 40
scroll down 10
expect '#{scroll_position}|#{selection_active}|#{pane_unseen_changes}' '0|1|1'
test_tmux send-keys -t "$TMUX_PANE" -X clear-selection
expect '#{scroll_position}' 4
test_tmux set-option -g @smooth-scroll-exit-copy-mode-at-bottom false
scroll down 4
expect '#{scroll_position}' 0

scroll up 3
test_tmux set-option -gu @smooth-scroll-exit-copy-mode-at-bottom \; set-option -g @smooth-scroll-speed 500
scroll down 3 &
animation=$!
expect '#{scroll_position}' 2
test_tmux send-keys -t "$TMUX_PANE" -X refresh-off
write_lines 41 45
wait "$animation"
expect '#{scroll_position}' 5
echo 'Streaming output passed'
