# Antigravity をその場で起動する

`ws-new` スキルが、作業を作ったあとに読む手順。tmux のセッション名は `ws-<フォルダ名の日付を除いた部分>-antigravity`。起動するかは、ユーザーに聞いてから決める。

```bash
tmux new-session -d -s <session> -c <作業の絶対パス> -x 200 -y 50 'agy'
sleep 8; tmux capture-pane -t <session> -p
```

- 初回は、そのフォルダを信頼するかを聞かれる。信頼しないと、作業のフック（`.agents/hooks.json`）が何も言わずに動かない。選択肢の並びを capture-pane で確かめてから、信頼するほうを選ぶ。
- 起動後に `/hooks` で、作業のフックが読み込まれていることを確かめる。一覧に出るのは `PreToolUse` と `Stop` の 2 つ（それぞれ 1 hook）。開始時のフック（`SessionStart`）は、この一覧に種類ごと出ないが、動く。2 つが出ていなければ、フックが読み込まれておらず、開始時の状態とロールの指示も渡っていないので、`session-start` スキルを使う。
- 外から開く方法は、ユーザーが望んだときだけ案内する（`/remote-control on`。同じ Google アカウントでサインインしたブラウザから開ける。契約によっては使えない）。
- 起動後に capture-pane で画面を確かめ、エラーがあればそのまま伝える。
