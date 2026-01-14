#!/opt/homebrew/bin/bash
# tmux-manager.sh - tmux ペイン管理メインスクリプト
# 外部エージェント（Claude, Gemini, Codex）やプロセスを別ペインで管理

set -e

# メインスクリプトのディレクトリを固定（モジュールで上書きされないよう別名）
TMUX_MANAGER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# モジュール読み込み（順序重要）
source "$TMUX_MANAGER_DIR/lib/session.sh"
source "$TMUX_MANAGER_DIR/lib/pane.sh"
source "$TMUX_MANAGER_DIR/lib/capture.sh"
source "$TMUX_MANAGER_DIR/lib/wait.sh"
source "$TMUX_MANAGER_DIR/config/patterns.sh"

# ヘルプ表示
show_help() {
    cat << 'EOF'
tmux-manager - tmux ペイン管理ツール

Usage:
    tmux-manager <command> [options]

Commands:
    new <name> [--type TYPE] [--cwd DIR]
        新しいペインを作成
        TYPE: shell (default), claude, gemini, codex

    list
        アクティブなペイン一覧を表示

    send <name> <input>
        ペインに入力を送信（対話モード用）

    run <name> <command>
        ペインでコマンドを実行し完了を待つ

    agent <name> <prompt>
        エージェントタスクを実行（-p モード）

    output <name> [--lines N]
        ペインの出力を取得

    wait <name> [--timeout N] [--mode marker|prompt|idle]
        ペインの完了を待つ

    kill <name>
        ペインを終了

    killall
        全ペインを終了

    status <name>
        ペインの状態を表示

    attach [name]
        tmux セッションにアタッチ

Examples:
    # シェルペイン作成
    tmux-manager new worker1

    # Claude エージェント用ペイン作成
    tmux-manager new ai1 --type claude

    # コマンド実行
    tmux-manager run worker1 "npm run build"

    # エージェントタスク実行
    tmux-manager agent ai1 "このコードをレビューして"

    # 出力取得
    tmux-manager output worker1

    # 完了待ち
    tmux-manager wait worker1 --timeout 60

EOF
}

# コマンドパース
cmd_new() {
    local name=""
    local type="shell"
    local cwd="$(pwd)"

    while [[ $# -gt 0 ]]; do
        case $1 in
            --type)
                type="$2"
                shift 2
                ;;
            --cwd)
                cwd="$2"
                shift 2
                ;;
            *)
                if [[ -z "$name" ]]; then
                    name="$1"
                fi
                shift
                ;;
        esac
    done

    if [[ -z "$name" ]]; then
        echo "Error: name is required"
        return 1
    fi

    create_pane "$name" "$type" "$cwd"
}

cmd_list() {
    list_panes
}

cmd_send() {
    local name="$1"
    shift
    local input="$*"

    if [[ -z "$name" || -z "$input" ]]; then
        echo "Usage: tmux-manager send <name> <input>"
        return 1
    fi

    send_to_pane "$name" "$input"
}

cmd_run() {
    local name="$1"
    shift
    local cmd="$*"
    local timeout=300

    if [[ -z "$name" || -z "$cmd" ]]; then
        echo "Usage: tmux-manager run <name> <command>"
        return 1
    fi

    run_task "$name" "$cmd" "$timeout"
}

cmd_agent() {
    local name="$1"
    shift
    local prompt="$*"
    local timeout=600

    if [[ -z "$name" || -z "$prompt" ]]; then
        echo "Usage: tmux-manager agent <name> <prompt>"
        return 1
    fi

    run_agent_task "$name" "$prompt" "$timeout"
}

cmd_output() {
    local name=""
    local lines=100

    while [[ $# -gt 0 ]]; do
        case $1 in
            --lines)
                lines="$2"
                shift 2
                ;;
            *)
                if [[ -z "$name" ]]; then
                    name="$1"
                fi
                shift
                ;;
        esac
    done

    if [[ -z "$name" ]]; then
        echo "Usage: tmux-manager output <name> [--lines N]"
        return 1
    fi

    capture_output "$name" "$lines"
}

cmd_wait() {
    local name=""
    local timeout=300
    local mode="marker"

    while [[ $# -gt 0 ]]; do
        case $1 in
            --timeout)
                timeout="$2"
                shift 2
                ;;
            --mode)
                mode="$2"
                shift 2
                ;;
            *)
                if [[ -z "$name" ]]; then
                    name="$1"
                fi
                shift
                ;;
        esac
    done

    if [[ -z "$name" ]]; then
        echo "Usage: tmux-manager wait <name> [--timeout N] [--mode marker|prompt|idle]"
        return 1
    fi

    case "$mode" in
        marker)
            # マーカー待ちは run コマンドで使用されるので、ここでは prompt を使う
            wait_for_prompt "$name" "$timeout"
            ;;
        prompt)
            wait_for_prompt "$name" "$timeout"
            ;;
        idle)
            wait_for_idle "$name" 3 "$timeout"
            ;;
        *)
            echo "Unknown mode: $mode"
            return 1
            ;;
    esac
}

cmd_kill() {
    local name="$1"

    if [[ -z "$name" ]]; then
        echo "Usage: tmux-manager kill <name>"
        return 1
    fi

    kill_pane "$name"
}

cmd_killall() {
    kill_all_panes
}

cmd_status() {
    local name="$1"

    if [[ -z "$name" ]]; then
        echo "Usage: tmux-manager status <name>"
        return 1
    fi

    if ! pane_exists "$name"; then
        echo "Pane '$name' not found"
        return 1
    fi

    echo "=== Pane: $name ==="

    if command -v jq &>/dev/null && [[ -f "$STATE_FILE" ]]; then
        jq --arg n "$name" '.[$n] // "No state"' "$STATE_FILE"
    fi

    echo ""
    echo "=== Last 10 lines ==="
    tail_output "$name" 10
}

cmd_attach() {
    local name="${1:-}"

    if ! session_exists; then
        echo "No session to attach"
        return 1
    fi

    if [[ -n "$name" ]]; then
        tmux select-window -t "$TMUX_SESSION:$name" 2>/dev/null || true
    fi

    tmux attach-session -t "$TMUX_SESSION"
}

# メイン
main() {
    if [[ $# -eq 0 ]]; then
        show_help
        exit 0
    fi

    local command="$1"
    shift

    case "$command" in
        new)
            cmd_new "$@"
            ;;
        list|ls)
            cmd_list
            ;;
        send)
            cmd_send "$@"
            ;;
        run)
            cmd_run "$@"
            ;;
        agent)
            cmd_agent "$@"
            ;;
        output|out)
            cmd_output "$@"
            ;;
        wait)
            cmd_wait "$@"
            ;;
        kill)
            cmd_kill "$@"
            ;;
        killall)
            cmd_killall
            ;;
        status)
            cmd_status "$@"
            ;;
        attach)
            cmd_attach "$@"
            ;;
        help|-h|--help)
            show_help
            ;;
        *)
            echo "Unknown command: $command"
            show_help
            exit 1
            ;;
    esac
}

main "$@"
