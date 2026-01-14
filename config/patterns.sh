#!/opt/homebrew/bin/bash
# patterns.sh - プロンプトパターン定義
# メインスクリプトから source される前提

# 二重読み込み防止
[[ -n "${_PATTERNS_SH_LOADED:-}" ]] && return 0
_PATTERNS_SH_LOADED=1

# エージェント/シェルのプロンプトパターン
# 完了検知に使用
declare -A PROMPT_PATTERNS=(
    # Claude Code - 対話モードのプロンプト
    ["claude"]='(^> |╰─|claude>)'

    # Gemini CLI - 対話モードのプロンプト
    ["gemini"]='(^>>> |^❯ |gemini>)'

    # Codex CLI - 対話モードのプロンプト
    ["codex"]='(^codex> |^> )'

    # 一般的なシェルプロンプト
    ["shell"]='(\$ *$|# *$|% *$|❯ *$|> *$)'

    # bash 特有
    ["bash"]='(\$ *$|bash.*\$ *$)'

    # zsh 特有
    ["zsh"]='(% *$|❯ *$|➜ *$)'
)

# タスク完了マーカー
TASK_DONE_PREFIX="__TMUX_TASK_DONE_"
TASK_DONE_SUFFIX="__"

# マーカー生成
generate_marker() {
    echo "${TASK_DONE_PREFIX}${RANDOM}${TASK_DONE_SUFFIX}"
}

# パターン取得
get_prompt_pattern() {
    local type=${1:-shell}
    echo "${PROMPT_PATTERNS[$type]:-${PROMPT_PATTERNS[shell]}}"
}

# エージェントコマンド生成（非対話モード）
get_agent_command() {
    local type=$1
    local prompt=$2

    case "$type" in
        claude)
            # Claude Code の非対話モード
            echo "claude -p '$prompt'"
            ;;
        gemini)
            # Gemini CLI の非対話モード（-y で自動承認）
            echo "gemini -y '$prompt'"
            ;;
        codex)
            # Codex CLI の非対話モード
            echo "codex exec '$prompt'"
            ;;
        *)
            # シェルコマンドはそのまま
            echo "$prompt"
            ;;
    esac
}

# 対話モードエージェント起動コマンド
get_interactive_command() {
    local type=$1

    case "$type" in
        claude)
            echo "claude"
            ;;
        gemini)
            echo "gemini"
            ;;
        codex)
            echo "codex"
            ;;
        *)
            echo ""
            ;;
    esac
}
