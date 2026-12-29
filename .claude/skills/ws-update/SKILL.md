---
name: ws-update
description: 上流（abw 本体）の更新をこの環境に取り込む。取り込んだあとに環境・PC・既存の作業の側で要ること（MIGRATION.md）まで行う。「上流の更新を取り込んで」「abw を最新にして」と言われたとき、ws status が上流の更新を伝えたときに使う。
---

# 上流の更新を取り込む

目的は、この環境が abw の新しい仕組みを使える状態になり、既存の作業もそのまま続けられること。

## 取り込む前に成り立っていること

- この環境が、abw を元にした環境である（`upstream` リモートがある）。なければ、上流の URL をユーザーに確かめて登録する（`git remote add upstream <URL>`、`git remote set-url --push upstream DISABLE`）。abw 本体そのもの（`origin` が上流）では使わない。
- 環境のリポジトリに未コミットの変更がない。

## 取り込み

- `git fetch upstream && git merge upstream/main`
- 衝突したとき: `roles/common/` と `templates/project/` は上流のものを採る。`workspaces.txt` の作業の行、`retro/`、`knowledge/` のページ、`roles/<環境のロール>/` は環境のものを残す。`ws.conf` は、`キー=値` の行は環境のもの、コメントは上流のもの。`roles/skills-catalog.md` と `.gitleaks.toml` は、両方の追加を残す。どちらとも決まらないものは、ユーザーに確かめる。

## 終わったと言える状態

- `scripts/ws check` が OK で、`bash tests/run.sh` が通る。
- `MIGRATION.md` の、当てはまる項目が残っていない（環境・この PC・手元の作業。進め方は `MIGRATION.md` の冒頭にある）。残したものは、理由と一緒にユーザーに伝えてある。
- 環境のリポジトリと、変更した作業が、コミットされて push されている。
- ユーザーに伝えてある: 何が変わったか（使えるようになったこと）、作業の側で変えたこと、ほかの PC ですること。
