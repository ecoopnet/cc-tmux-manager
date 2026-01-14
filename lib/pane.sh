#!/opt/homebrew/bin/bash
# pane.sh - tmux ペイン操作モジュール
# メインスクリプトから source される前提（session.sh が先に読み込まれている必要あり）

# 二重読み込み防止
[[ -n "${_PANE_SH_LOADED:-}" ]] && return 0
_PANE_SH_LOADED=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${SCRIPT_DIR}/../state"
STATE_FILE="${STATE_DIR}/panes.json"

# 状態ファイル初期化
init_state() {
    mkdir -p "$STATE_DIR/logs"
    if [[ ! -f "$STATE_FILE" ]]; then
        echo '{}' > "$STATE_FILE"
    fi
}

# 状態更新
update_state() {
    local name=$1
    local type=$2
    local status=$3
    local cwd=$4
    local timestamp
    timestamp=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    init_state

    # jq がなければ簡易的に追記
    if command -v jq &>/dev/null; then
        local tmp
        tmp=$(mktemp)
        jq --arg name "$name" \
           --arg type "$type" \
           --arg status "$status" \
           --arg cwd "$cwd" \
           --arg ts "$timestamp" \
           '.[$name] = {"type": $type, "status": $status, "cwd": $cwd, "created": $ts, "last_update": $ts}' \
           "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
    fi
}

# 状態削除
remove_state() {
    local name=$1
    if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
        local tmp
        tmp=$(mktemp)
        jq --arg name "$name" 'del(.[$name])' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
    fi
}

# ペイン存在確認
pane_exists() {
    local name=$1
    tmux list-windows -t "$TMUX_SESSION" -F '#{window_name}' 2>/dev/null | grep -q "^${name}$"
}

# ペイン作成
create_pane() {
    local name=$1
    local type=${2:-shell}
    local cwd=${3:-$(pwd)}

    # セッション初期化
    init_session

    # 既存チェック
    if pane_exists "$name"; then
        echo "Error: Pane '$name' already exists"
        return 1
    fi

    # ウィンドウ作成
    tmux new-window -t "$TMUX_SESSION" -n "$name" -c "$cwd"

    # 状態記録
    update_state "$name" "$type" "idle" "$cwd"

    echo "Pane '$name' created (type: $type)"
    return 0
}

# ペイン削除
kill_pane() {
    local name=$1

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    tmux kill-window -t "$TMUX_SESSION:$name"
    remove_state "$name"

    echo "Pane '$name' killed"
    return 0
}

# 全ペイン削除
kill_all_panes() {
    if ! session_exists; then
        echo "No session to kill"
        return 1
    fi

    kill_session
    rm -f "$STATE_FILE"
    echo '{}' > "$STATE_FILE"

    echo "All panes killed"
    return 0
}

# ペイン一覧
list_panes() {
    if ! session_exists; then
        echo "No active session"
        return 0
    fi

    echo "=== Active Panes ==="
    tmux list-windows -t "$TMUX_SESSION" -F '#{window_index}: #{window_name}' 2>/dev/null | while read -r line; do
        local idx name
        idx=$(echo "$line" | cut -d: -f1)
        name=$(echo "$line" | cut -d: -f2 | xargs)

        # 状態ファイルから追加情報取得
        local type="shell"
        local status="unknown"
        if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
            type=$(jq -r --arg n "$name" '.[$n].type // "shell"' "$STATE_FILE")
            status=$(jq -r --arg n "$name" '.[$n].status // "unknown"' "$STATE_FILE")
        fi

        printf "  [%s] %-15s  type: %-8s  status: %s\n" "$idx" "$name" "$type" "$status"
    done
}

# コマンド送信
send_to_pane() {
    local name=$1
    shift
    local input="$*"

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    tmux send-keys -t "$TMUX_SESSION:$name" "$input" C-m
    return 0
}

# キー送信（Enterなし）
send_keys_raw() {
    local name=$1
    shift
    local keys="$*"

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    tmux send-keys -t "$TMUX_SESSION:$name" $keys
    return 0
}
