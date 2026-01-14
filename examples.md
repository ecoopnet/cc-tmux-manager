# tmux-manager 使用例集

`tmux-manager`は、`tmux`のペインをバックグラウンドワーカーとして管理し、コマンド実行やAIエージェントとの連携を自動化するためのコマンドラインツールです。

このドキュメントでは、基本的な使い方から応用例までを解説します。

## 前提条件

-   `tmux`がインストールされていること。
-   （エージェント連携を利用する場合）各種AIエージェントのCLI（例: `claude`, `gemini`）がインストールされ、利用可能な状態であること。

---

## 1. 基本操作

基本的なワーカーの作成、コマンド実行、管理方法です。

### 1.1. 新しいワーカー（ペイン）の作成

`new`コマンドで、バックグラウンドで動作する新しいシェル環境を作成します。ワーカーには一意の名前をつけます。

```bash
# "worker1" という名前のワーカーを作成
tmux-manager new worker1
```

### 1.2. ワーカーの一覧表示

`list`（または`ls`）コマンドで、現在アクティブなワーカーの一覧を確認できます。

```bash
tmux-manager list
```

出力例:
```
=== Active Panes ===
  [0] control           type: shell       status: idle
  [1] worker1           type: shell       status: idle
```

### 1.3. コマンドの実行

`run`コマンドで、指定したワーカー上で任意のシェルコマンドを実行します。コマンドの完了を自動的に待ちます。

```bash
# worker1で "ls -l" を実行し、完了を待つ
tmux-manager run worker1 "ls -l"
```

複数のコマンドを順次実行することも可能です。

```bash
# パッケージのインストールとビルドを順次実行
tmux-manager run worker1 "npm install && npm run build"
```

### 1.4. 出力の確認

`output`（または`out`）コマンドで、ワーカーの最新の出力を表示します。

```bash
# worker1の最新の出力を表示（デフォルトは100行）
tmux-manager output worker1
```

`--lines`オプションで行数を指定できます。

```bash
# 最後の5行だけ表示
tmux-manager output worker1 --lines 5
```

### 1.5. ワーカーの終了

`kill`コマンドで、指定したワーカーを終了します。

```bash
tmux-manager kill worker1
```

`killall`コマンドを使うと、管理下のすべてのワーカーを一括で終了できます。

```bash
tmux-manager killall
```

### 1.6. tmuxセッションへのアタッチ

`attach`コマンドで、`tmux-manager`が管理している`tmux`セッションに接続し、実際のペインの様子を確認できます。

```bash
# セッションにアタッチする
tmux-manager attach

# アタッチ後、指定したワーカーのウィンドウを選択状態にする
tmux-manager attach worker1
```
セッションからデタッチするには、`Ctrl-b`を押してから`d`を押します。

---

## 2. エージェント連携

AIエージェントを搭載したワーカーを作成し、タスクを依頼する例です。

### 2.1. エージェントワーカーの作成

`new`コマンドに`--type`オプションを付けて、特定のAIエージェント用のワーカーを作成します。対応するタイプは `claude`, `gemini` などです（`config/patterns.sh`で定義）。

```bash
# "ai-assistant" という名前でClaudeエージェント用のワーカーを作成
tmux-manager new ai-assistant --type claude
```

### 2.2. エージェントへのタスク依頼

`agent`コマンドで、エージェントにプロンプトを渡してタスクを実行させます。内部的には、各エージェントの非対話モード（`claude -p ...`など）が呼び出されます。

```bash
# ai-assistantにディレクトリ構造の分析を依頼
tmux-manager agent ai-assistant "現在のディレクトリ構造をツリー形式で表示してください。"
```

コマンド完了後、`output`で結果を確認します。

```bash
tmux-manager output ai-assistant
```

### 2.3. 対話モードでの利用

`send`コマンドを使うと、ワーカーに対話的に入力を送信できます。これは、対話モードのAIエージェントとやりとりする際に便利です。

```bash
# 1. Geminiエージェントを作成
tmux-manager new my-gemini --type gemini

# 2. 対話モードを開始するコマンドを送信
#    (エージェントによってコマンドは異なります)
tmux-manager send my-gemini "gemini"

# 3. 応答プロンプトが出るまで少し待つ
tmux-manager wait my-gemini --mode prompt

# 4. 質問を送信
tmux-manager send my-gemini "こんにちは、あなたの名前は？"

# 5. 応答が完了するのを待つ（プロンプトが再度表示されるまで）
tmux-manager wait my-gemini --mode prompt

# 6. 結果を確認
tmux-manager output my-gemini
```

---

## 3. 並列実行

複数のワーカーを使い、重い処理を並列で実行させるシナリオです。

シェルのバックグラウンド実行機能（`&`）と組み合わせることで、複数の`tmux-manager run`コマンドを同時に実行できます。

以下の例では、2つのワーカーでそれぞれ異なるビルドタスクを並列実行し、すべての完了を待ちます。

```bash
#!/bin/bash

# 2つのワーカーを作成
tmux-manager new builder1 --cwd /path/to/project1
tmux-manager new builder2 --cwd /path/to/project2

echo "Starting parallel builds..."

# 各ワーカーでビルドコマンドをバックグラウンド実行
tmux-manager run builder1 "npm run build" &
PID1=$!

tmux-manager run builder2 "npm run build" &
PID2=$!

# すべてのバックグラウンドジョブの完了を待つ
wait $PID1
echo "Builder1 has finished."
tmux-manager output builder1 --lines 20

wait $PID2
echo "Builder2 has finished."
tmux-manager output builder2 --lines 20

echo "All builds completed."

# ワーカーをクリーンアップ
tmux-manager killall
```

このスクリプトを実行すると、`builder1`と`builder2`でのビルドが同時に開始され、より短い時間で全体の処理を完了できます。

---

## 4. 設定

`config/patterns.sh` ファイルを編集することで、`tmux-manager`の挙動をカスタマイズできます。

-   `PROMPT_PATTERNS`: シェルやエージェントのプロンプト（コマンド入力待ちの状態）を正規表現で定義します。`wait --mode prompt`での完了検知に使われます。
-   `get_agent_command`: `agent`コマンドが実行された際に、内部でどのようなコマンドに変換されるかを定義します。
-   `get_interactive_command`: エージェントの対話モードを開始するコマンドを定義します。

新しいツールや、カスタムされたシェルプロンプトに対応させたい場合にこのファイルを変更します。
