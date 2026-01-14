#!/opt/homebrew/bin/bash
# wait.sh - 完了検知モジュール
# メインスクリプトから source される前提

# 二重読み込み防止
[[ -n "${_WAIT_SH_LOADED:-}" ]] && return 0
_WAIT_SH_LOADED=1

# マーカーで完了待ち（非対話モード用）
wait_for_marker() {
    local name=$1
    local marker=$2
    local timeout=${3:-300}  # デフォルト5分
    local interval=${4:-0.5}
    local elapsed=0

    while (( $(echo "$elapsed < $timeout" | bc -l) )); do
        if capture_output "$name" 50 | grep -qF "$marker"; then
            return 0
        fi
        sleep "$interval"
        elapsed=$(echo "$elapsed + $interval" | bc)
    done

    echo "Timeout waiting for marker"
    return 1
}

# プロンプトパターンで完了待ち（対話モード用）
wait_for_prompt() {
    local name=$1
    local timeout=${2:-300}
    local interval=${3:-0.5}
    local elapsed=0

    # ペインのタイプを取得
    local type="shell"
    if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
        type=$(jq -r --arg n "$name" '.[$n].type // "shell"' "$STATE_FILE")
    fi

    local pattern
    pattern=$(get_prompt_pattern "$type")

    while (( $(echo "$elapsed < $timeout" | bc -l) )); do
        # 最後の5行をチェック
        local output
        output=$(capture_output "$name" 10 | tail -5)

        if echo "$output" | grep -qE "$pattern"; then
            return 0
        fi

        sleep "$interval"
        elapsed=$(echo "$elapsed + $interval" | bc)
    done

    echo "Timeout waiting for prompt"
    return 1
}

# アイドル検知（出力が止まるまで待つ）
wait_for_idle() {
    local name=$1
    local idle_seconds=${2:-3}  # N秒出力なし
    local timeout=${3:-300}
    local interval=0.5
    local elapsed=0
    local idle_count=0
    local last_output=""

    while (( $(echo "$elapsed < $timeout" | bc -l) )); do
        local current_output
        current_output=$(capture_output "$name" 20)

        if [[ "$current_output" == "$last_output" ]]; then
            idle_count=$((idle_count + 1))
            if (( $(echo "$idle_count * $interval >= $idle_seconds" | bc -l) )); then
                return 0
            fi
        else
            idle_count=0
            last_output="$current_output"
        fi

        sleep "$interval"
        elapsed=$(echo "$elapsed + $interval" | bc)
    done

    echo "Timeout waiting for idle"
    return 1
}

# 非対話タスク実行（コマンド実行 + 完了待ち）
run_task() {
    local name=$1
    local cmd=$2
    local timeout=${3:-300}

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    # マーカー生成
    local marker
    marker=$(generate_marker)

    # 状態更新
    if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
        local tmp
        tmp=$(mktemp)
        jq --arg n "$name" '.[$n].status = "running"' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
    fi

    # コマンド実行（完了後にマーカー出力）
    tmux send-keys -t "$TMUX_SESSION:$name" "$cmd; echo '$marker'" C-m

    # マーカー待ち
    if wait_for_marker "$name" "$marker" "$timeout"; then
        # 状態更新
        if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
            local tmp
            tmp=$(mktemp)
            jq --arg n "$name" '.[$n].status = "idle"' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
        fi
        echo "Task completed"
        return 0
    else
        # タイムアウト
        if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
            local tmp
            tmp=$(mktemp)
            jq --arg n "$name" '.[$n].status = "timeout"' "$STATE_FILE" > "$tmp" && mv "$tmp" "$STATE_FILE"
        fi
        echo "Task timeout"
        return 1
    fi
}

# エージェントタスク実行（-p モード）
run_agent_task() {
    local name=$1
    local prompt=$2
    local timeout=${3:-600}  # エージェントは長めに

    if ! pane_exists "$name"; then
        echo "Error: Pane '$name' not found"
        return 1
    fi

    # ペインのタイプを取得
    local type="shell"
    if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
        type=$(jq -r --arg n "$name" '.[$n].type // "shell"' "$STATE_FILE")
    fi

    # エージェントコマンド生成
    local cmd
    cmd=$(get_agent_command "$type" "$prompt")

    # タスク実行
    run_task "$name" "$cmd" "$timeout"
}

# 複数ペインの完了待ち
wait_for_all() {
    local timeout=${1:-300}
    shift
    local panes=("$@")

    local all_done=false
    local elapsed=0
    local interval=1

    while ! $all_done && (( $(echo "$elapsed < $timeout" | bc -l) )); do
        all_done=true

        for pane in "${panes[@]}"; do
            if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
                local status
                status=$(jq -r --arg n "$pane" '.[$n].status // "unknown"' "$STATE_FILE")
                if [[ "$status" == "running" ]]; then
                    all_done=false
                    break
                fi
            fi
        done

        if ! $all_done; then
            sleep "$interval"
            elapsed=$((elapsed + interval))
        fi
    done

    if $all_done; then
        echo "All tasks completed"
        return 0
    else
        echo "Timeout waiting for all tasks"
        return 1
    fi
}
