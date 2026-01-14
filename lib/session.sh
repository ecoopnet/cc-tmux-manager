#!/opt/homebrew/bin/bash
# session.sh - tmux セッション管理モジュール
# メインスクリプトから source される前提

# 二重読み込み防止
[[ -n "${_SESSION_SH_LOADED:-}" ]] && return 0
_SESSION_SH_LOADED=1

# 専用セッション名
export TMUX_SESSION="claude-workers"

# セッション初期化
init_session() {
    if ! tmux has-session -t "$TMUX_SESSION" 2>/dev/null; then
        tmux new-session -d -s "$TMUX_SESSION" -n "control"
        echo "Session '$TMUX_SESSION' created"
        return 0
    fi
    return 0
}

# セッション存在確認
session_exists() {
    tmux has-session -t "$TMUX_SESSION" 2>/dev/null
}

# セッション終了
kill_session() {
    if session_exists; then
        tmux kill-session -t "$TMUX_SESSION"
        echo "Session '$TMUX_SESSION' killed"
        return 0
    fi
    echo "Session '$TMUX_SESSION' not found"
    return 1
}

# セッション情報表示
session_info() {
    if session_exists; then
        tmux display-message -t "$TMUX_SESSION" -p "Session: #{session_name}, Windows: #{session_windows}"
    else
        echo "Session '$TMUX_SESSION' not found"
        return 1
    fi
}
