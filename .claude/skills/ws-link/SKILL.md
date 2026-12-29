---
name: ws-link
description: 作業のシンボリックリンクと AGENTS.md / opencode.json のロール記述を再生成する（scripts/ws link）。ロールやスキルを追加・変更した後、上流の更新を取り込んだ後に使う。
---

# 作業のリンクを再生成する

何度実行しても同じ結果になる。

## 手順

1. 対象を決める。対象の作業は `workspaces.txt` に登録されている必要がある（`scripts/ws link <folder>`）。
2. すべての作業に反映するときは `scripts/ws link --all`（手元にあって閉じていない作業）。変わった作業は、それぞれでコミットする。
3. 実行後に `scripts/ws check` を実行し、問題がないことを確認する。

## いつ使うか

- 作業のロールを変えたとき（`workspaces.txt` の 3 列目を編集してから実行する）
- `roles/` にスキルやプラグインを追加・昇格したとき
- 上流の更新を取り込んだとき
- リンク切れを直したいとき

AGENTS.md の `ws:roles` ブロック（ロールの指示と `.ai/decisions.md` の読み込み）だけが書き換わり、それ以外の記述は変わらない。`.ai/decisions.md` がない作業には、空のものが作られる。
