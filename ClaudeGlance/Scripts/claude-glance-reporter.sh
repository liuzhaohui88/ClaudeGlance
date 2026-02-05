#!/bin/bash
#
# claude-glance-reporter.sh
# Claude Glance Hook Reporter (Auto-generated)
#

GLANCE_SOCKET="/tmp/claude-glance.sock"
GLANCE_HTTP="http://localhost:19847/api/status"
PROTOCOL_VERSION=1

get_session_id() {
    # 1. 优先使用 Claude 提供的会话 ID
    if [[ -n "$CLAUDE_SESSION_ID" ]]; then
        echo "$CLAUDE_SESSION_ID"
        return
    fi

    # 2. iTerm2 分割窗口：每个 pane 有独立的 ITERM_SESSION_ID
    if [[ -n "$ITERM_SESSION_ID" ]]; then
        if command -v md5 &> /dev/null; then
            echo "$ITERM_SESSION_ID" | md5 | head -c 8
        else
            echo "$ITERM_SESSION_ID" | md5sum | head -c 8
        fi
        return
    fi

    # 3. Ghostty 分割窗口：用 GHOSTTY_RESOURCES_DIR + 父进程 ID 区分
    if [[ -n "$GHOSTTY_RESOURCES_DIR" ]]; then
        if command -v md5 &> /dev/null; then
            echo "ghostty-$PPID" | md5 | head -c 8
        else
            echo "ghostty-$PPID" | md5sum | head -c 8
        fi
        return
    fi

    # 4. 其他终端：尝试用 TERM_SESSION_ID
    if [[ -n "$TERM_SESSION_ID" ]]; then
        if command -v md5 &> /dev/null; then
            echo "$TERM_SESSION_ID" | md5 | head -c 8
        else
            echo "$TERM_SESSION_ID" | md5sum | head -c 8
        fi
        return
    fi

    # 5. 最后兜底：用 TTY + PPID 组合
    local tty_info
    tty_info=$(tty 2>/dev/null || echo "notty")
    if command -v md5 &> /dev/null; then
        echo "${tty_info}-${PPID}" | md5 | head -c 8
    elif command -v md5sum &> /dev/null; then
        echo "${tty_info}-${PPID}" | md5sum | head -c 8
    else
        echo "session-$$"
    fi
}

get_terminal_name() {
    if [[ -n "$TERM_PROGRAM" ]]; then
        echo "$TERM_PROGRAM"
    elif [[ -n "$TERMINAL_EMULATOR" ]]; then
        echo "$TERMINAL_EMULATOR"
    elif [[ -n "$ITERM_SESSION_ID" ]]; then
        echo "iTerm2"
    elif [[ -n "$GHOSTTY_RESOURCES_DIR" ]]; then
        echo "Ghostty"
    else
        echo "Terminal"
    fi
}

main() {
    local hook_event="$1"
    local hook_input
    hook_input=$(cat)

    if [[ -z "$hook_input" ]]; then
        hook_input="{}"
    fi

    local session_id
    session_id=$(get_session_id)

    local terminal_name
    terminal_name=$(get_terminal_name)

    local project_name
    project_name=$(basename "$(pwd)")

    local cwd
    cwd=$(pwd)

    local timestamp
    # macOS 的 date 不支持 %N（纳秒/毫秒），直接用秒级时间戳再补三个0
    timestamp=$(date +%s)000

    local payload
    payload=$(cat <<EOF
{
  "protocol_version": $PROTOCOL_VERSION,
  "session_id": "$session_id",
  "terminal": "$terminal_name",
  "project": "$project_name",
  "cwd": "$cwd",
  "timestamp": $timestamp,
  "event": "$hook_event",
  "data": $hook_input
}
EOF
)

    send_to_hud "$payload"
}

send_to_hud() {
    local payload="$1"

    if [[ -S "$GLANCE_SOCKET" ]]; then
        echo "$payload" | nc -U "$GLANCE_SOCKET" 2>/dev/null && return 0
    fi

    if command -v curl &> /dev/null; then
        curl -s -X POST "$GLANCE_HTTP" \
            -H "Content-Type: application/json" \
            -d "$payload" \
            --connect-timeout 1 \
            --max-time 2 \
            2>/dev/null || true
    fi
}

main "$@"

exit 0