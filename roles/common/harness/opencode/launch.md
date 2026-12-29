# OpenCode をその場で起動する（`opencode pair --remote` で外からブラウザで使う）

`ws-new` スキルが、作業を作ったあとに読む手順。tmux のセッション名は `ws-<フォルダ名の日付を除いた部分>-opencode`。OpenCode を選んだときは、起動までは聞かずに行う。外から開けるようにする（`opencode pair --remote`）かは、起動とは別に聞く。

OpenCode 2.0 以上が必要。`opencode --version` が 1.x なら起動せず、2.0 以上にする必要があると伝える（1.x では作業のプラグインが動かない）。

```bash
tmux new-session -d -s <session> -c <作業の絶対パス> -x 200 -y 50 'opencode'
sleep 8; tmux capture-pane -t <session> -p
# 最初のプロンプトを送るまでセッションが始まらないので、session-start を頼む
tmux send-keys -t <session> Escape
tmux send-keys -t <session> -l 'session-start スキルを実行してください'
sleep 1; tmux send-keys -t <session> Enter
sleep 30; tmux capture-pane -t <session> -p
```

外から開けるようにするかを、次のことを伝えて聞く: この PC の OpenCode のサーバーが、インターネットから開けるようになる（開くにはパスワードかペアリングリンクが要る）。この作業だけでなく、この PC の OpenCode で開くほかの作業にも及び、やめるまで続く。了承を得たときだけ、実行する。

```bash
(cd <作業の絶対パス> && opencode pair --remote --yes </dev/null)
```

- `/session-start` は TUI では使えない（スキルは `/` コマンドに出ないため「No matching commands」になり、Enter で送信されない）。`/` を付けずに文章で頼む。`opencode --prompt` も入力欄に入るだけで送信されない。
- 送る前に capture-pane で入力欄（`Ask anything…`）が見えていることを確かめる。初回の「What's new」は `Escape` で閉じる。
- 送信後、capture-pane で session-start の報告（状況の要約）が出始めたことを確かめる。終わるのを待たずに次へ進んでよい。

- OpenCode 2 では、TUI もブラウザも PC に 1 つの共有サーバー（バックグラウンドサービス）につながる。TUI を起動するとサービスも起動し、作業が登録される。
- 初回は TUI に「What's new」が出ることがある。作業には影響しないので、そのままでよい。OpenCode には Claude Code のような「信頼しますか」の確認はない。
- `--remote` は OpenTunnel 経由でサーバーをインターネットから開けるようにする。`--yes` は、初回の「公開してよいか」の確認に答えるもの。ユーザーの了承を得ていないときは付けず、このコマンドも実行しない。通信は暗号化され、開くにはサーバーのパスワード（自動設定）かペアリングリンクが必要。
- `opencode pair` が表示した接続リンク（外から開ける URL）をユーザーに見せる。リンクは 1 回限りで 5 分で切れる。切れたら `opencode pair --remote` をもう一度実行する。ブラウザで開いたら、作業（フォルダ名）を選んで使うよう伝える。
- 表示に失敗やエラーがあれば、出力をそのまま伝える。
- リモート公開はサービスの設定として残り、他の作業の OpenCode にも及ぶ。やめるときは `opencode service set remote false`（反映には `opencode service start`）と伝える。
- tmux を止めてもバックグラウンドサービスが残る（止めるのは `opencode service stop`。他の作業の OpenCode も止まる）。
