---
name: ws-rename
description: 作業の名前を変える（scripts/ws rename）。「作業の名前を変えたい」「フォルダ名を直したい」と言われたとき、ws check が workspaces.txt にない作業フォルダを指摘したときに使う。
---

# 作業の名前を変える

`scripts/ws rename <folder> <new-name> [--remote]` は、フォルダ（日付はそのまま）、`workspaces.txt` の行、ロールへのリンクを直す。

## 事前確認

- 新しい名前は小文字英数字とハイフン。対象システムやフェーズがあれば `<対象システム>-p<フェーズ番号>-<内容>`。
- その作業フォルダで動いているハーネスや tmux セッションがあれば、先に終了する（フォルダが動くと続けられない）。
- リモートのリポジトリ名も変えるか。変えるのは外向きの操作なので、ユーザーに確認してから `--remote` を付ける（`gh` を使う）。

## 手順

1. `scripts/ws rename <folder> <new-name>`（リモートも変えるなら `--remote`）
2. `scripts/ws check` で確かめる。
3. この環境のリポジトリで `workspaces.txt` をコミットして push する。

## 伝えること

- ほかの環境では、`workspaces.txt` を取り込んだあとに同じコマンドを実行すると、フォルダの名前だけが変わる。
- Claude Code の会話の履歴は場所ごとに持たれるので、前の名前での会話は `claude --resume` の一覧に出なくなる。会話記録は作業の `.ai/sessions/` に残っている。
- `--remote` を付けなかったときは、リモートのリポジトリ名は元のまま。
