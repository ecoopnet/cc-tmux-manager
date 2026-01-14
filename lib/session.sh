#!/opt/homebrew/bin/bash
# session.sh - tmux セッション管理モジュール
# メインスクリプトから source される前提

# 二重読み込み防止
[[ -n "${_SESSION_SH_LOADED:-}" ]] && return 0
_SESSION_SH_LOADED=1

# セッション名の決定（優先順位: 環境変数 > ディレクトリベース > デフォルト）
# 複数 Claude Code セッションの衝突を防ぐ
if [[ -n "${TMUX_MANAGER_SESSION:-}" ]]; then
    # 環境変数で明示指定
    export TMUX_SESSION="$TMUX_MANAGER_SESSION"
elif [[ -n "${CLAUDE_SESSION_ID:-}" ]]; then
    # Claude Code のセッション ID があれば使用
    export TMUX_SESSION="claude-${CLAUDE_SESSION_ID:0:8}"
else
    # デフォルト: カレントディレクトリのハッシュでユニーク化
    _dir_hash=$(echo "$PWD" | md5 | cut -c1-8)
    export TMUX_SESSION="claude-workers-${_dir_hash}"
fi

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
