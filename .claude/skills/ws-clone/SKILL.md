---
name: ws-clone
description: workspaces.txt にあって手元にない作業を取得する（scripts/ws clone）。別の PC で作業を引き継ぐときに使う。
---

# 作業を手元に取得する

## 手順

1. 最新の作業一覧を取り込む: `git pull`（未コミットの変更があれば先にユーザーに確認する）。
2. 取得する: 全件なら `scripts/ws clone`、1 件なら `scripts/ws clone <folder>`。
3. 結果を伝える。「URL が未設定のためクローンできません」と出た作業は、リモートがない（`-`）ので他の PC からは取得できない。元の PC でリモートを作って push してもらう。

## 補足

- 閉じた作業（`workspaces.txt` の 4 列目に日付がある）は、全件の取得では clone されない。要るときは `scripts/ws clone <folder>` で個別に取得する。
- clone 後に、リンクの生成と `pre-commit install` まで自動で行われる。
- 取得後に `scripts/ws check` で整合性を確認するとよい。
