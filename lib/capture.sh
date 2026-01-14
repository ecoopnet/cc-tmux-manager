#!/opt/homebrew/bin/bash
# capture.sh - tmux 出力キャプチャモジュール
# メインスクリプトから source される前提

# 二重読み込み防止
[[ -n "${_CAPTURE_SH_LOADED:-}" ]] && return 0
_CAPTURE_SH_LOADED=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/../state/logs"

# 出力取得
capture_output() {
    local name=$1
    local lines=${2:-100}  # デフォルト100行

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    # 履歴全体をキャプチャ
    if [[ "$lines" == "all" ]]; then
        tmux capture-pane -t "$TMUX_SESSION:$name" -p -S -
    else
        # 最後のN行
        tmux capture-pane -t "$TMUX_SESSION:$name" -p -S -"$lines"
    fi
}

# 出力をファイルに保存
save_output() {
    local name=$1
    local output_file="${LOG_DIR}/${name}.log"

    mkdir -p "$LOG_DIR"

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    tmux capture-pane -t "$TMUX_SESSION:$name" -p -S - > "$output_file"
    echo "Output saved to: $output_file"
    return 0
}

# ログファイル読み取り
read_log() {
    local name=$1
    local lines=${2:-50}
    local log_file="${LOG_DIR}/${name}.log"

    if [[ ! -f "$log_file" ]]; then
        echo "No log file for '$name'"
        return 1
    fi

    tail -n "$lines" "$log_file"
}

# 最後のN行を取得
tail_output() {
    local name=$1
    local lines=${2:-20}

    capture_output "$name" "$lines" | tail -n "$lines"
}

# 出力からパターン検索
grep_output() {
    local name=$1
    local pattern=$2

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    capture_output "$name" "all" | grep -E "$pattern"
}

# 出力クリア（履歴をクリア）
clear_output() {
    local name=$1

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    tmux clear-history -t "$TMUX_SESSION:$name"
    echo "Output cleared for '$name'"
    return 0
}
