# Claude Code をその場で起動する（リモートコントロール有効）

`ws-new` スキルが、作業を作ったあとに読む手順。tmux のセッション名は `ws-<フォルダ名の日付を除いた部分>-claude`。起動するかは、ユーザーに聞いてから決める。

```bash
tmux new-session -d -s <session> -c <作業の絶対パス> -x 200 -y 50 'claude --remote-control <フォルダ名>'
sleep 8; tmux capture-pane -t <session> -p
```

- 初回は「Is this a project you created or one you trust?」が出る。**既定は `No, exit`** なので、Enter だけを送ってはいけない。`tmux send-keys -t <session> Down`、少し待って `Enter` で `Yes, I trust this folder` を選ぶ。選択肢の並びを capture-pane で確かめてから送る。
- 続けて hooks や設定の承認が出たら、内容（`.roles/common/harness/claude/hook` と `.roles/common/plugins/` 以下のスクリプト）を確認してから、同様に承認する。
- 「Allow external CLAUDE.md file imports?」が出たら、`Yes, allow external imports` を選ぶ（作業の `AGENTS.md` が、環境の `roles/` を読み込むため）。`scripts/ws sessions restore` は、読み込むのが作業の中と環境の `roles/`・`knowledge/` だけなら、自動でそう答える。
- 起動後に capture-pane で `/remote-control is active` の行を探し、そこにある URL（`https://claude.ai/code/session_…`）をユーザーに見せる。出ていなければ、画面の内容をそのまま伝える。
