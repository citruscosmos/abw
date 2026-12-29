# Codex

codex-cli 0.171.0 で確かめた内容です（2026-11-22、ChatGPT の無料プランでサインイン）。入出力の記録は `tests/fixtures/codex-0.171.0/` にあります。

## 作業に置くもの

| 場所 | 何か |
| --- | --- |
| `AGENTS.md` | Codex が自分で読む。`@` で指したファイルは読まないので、その本文は開始時のフックが渡す |
| `.agents/skills/` | ロールのスキルと、作業のスキル（`.claude/skills/` の実体）へのリンク |
| `.codex/hooks.json` | フック。`hook start`（開始時）、`hook guard`（`apply_patch` の前）、`hook stop`（ターンの終わり） |

## 確かめたこと

- フックは、人がいない実行（`codex exec`）でも動く。入力は `session_id`、`transcript_path`、`cwd`、`tool_name`、`tool_input` など。
- 開始時は `hookSpecificOutput.additionalContext` が文脈に入る。
- ファイルの変更は `apply_patch` で、`tool_input.command` にパッチの文章（`*** Add File:`、`*** Update File:`、`*** Delete File:`、`*** Move to:`）が入る。`permissionDecision: "deny"` で止まり、理由がエージェントに伝わる。
- ターンの終わりは、`{"decision":"block","reason":…}` を返すと、その文章を受けてセッションが続く（`stop_hook_active` が付くので 1 回だけ）。
- 会話記録は `transcript_path` にある（`~/.codex/sessions/年/月/日/rollout-….jsonl`）。最初の行にアカウントの id が入っているので、保存するときに取り除く。
- セッションの終わりのフックは 3 秒までしか待たれないので、会話記録はターンの終わりごとに保存する。
- スキルは `.agents/skills/` から読まれる。リンクでもよく、`.agents/skills` そのものがリンクでもよい。

## 人が行うこと（初回）

- 作業フォルダを信頼する（しないと `.codex/` が読まれない）。
- `/hooks` で、作業のフックの内容を確かめて承認する。内容が変わったフックは、もう一度承認するまで動かない。

## シェルのコマンドによる変更

`hook guard` が見るのは `apply_patch` だけです。シェルのコマンド（`sed -i`、`mv` など）による変更は止めません。どのハーネスでも同じです。

## 無人実行

`scripts/ws run <folder> --harness codex` で使えます。Claude Code の無人実行とは、次の点が違います。

| | Codex での無人実行 |
| --- | --- |
| セッションをとどめる仕組み | Codex のサンドボックス（`-s workspace-write`）。セッションのコマンドは、すべてこの中で動く |
| 読むこと | どこでもできる |
| 書くこと | 作業フォルダの中と、`unattended.allow` の `write` の場所（`--add-dir`）。`.git`、`.codex`、`.agents` には書けない。`/tmp` と `$TMPDIR` にも書けない（Codex の既定では書けるので、閉じている） |
| ネットワーク | コマンドからは使えない（Codex 自身の Web 検索は別） |
| `unattended.allow` の `run`（コマンド） | 使われない。Codex は、コマンドをサンドボックスの外で動かす設定を、1 回の実行に限って渡す方法を持たないため |
| `unattended.allow` の `tool` | 使われない |
| コミットと push | セッションはできない（`.git` に書けない）。セッションが `.ai/commit-message` に 1 行書き、終わったあとに実行の側がコミットする。push は `run git push` が許されているときだけ |
| 設定 | ユーザーの設定も作業の設定も読まない（`--ignore-user-config`、`--ignore-rules`。信頼していない作業の `.codex/` は読まれない）。フックは、その 1 回の起動に限って、この環境の `roles/common` のものを渡す（`--dangerously-bypass-hook-trust`。渡すフックが abw のものと決まっているため） |
| 渡せる引数（`--` の後ろ） | モデル（`-m`、`--model`）だけ |
| 費用 | 記録されない（Codex が報告しないため、0 になる） |

- **変えてはならないもの**: サンドボックスの中のコマンドは、作業フォルダの中なら書けます。ハーネスの設定、コミット時のフック、ロールへのリンクが変わっていたら、実行は異常終了になり、コミットされません。`input/` に置いてあったファイルが変わっていたときも、コミットされません。`apply_patch` による変更は、その場で拒否されます。
- **止められた操作**: Codex は、サンドボックスが止めたコマンドを実行の報告に出しません。そこで、実行のときだけ足すフック（`hook tooled`）が、コマンドの出力に拒否の文面（`Read-only file system`、`Operation not permitted`）があったものを書き留め、フックが止めたパッチと合わせて記録します。出力の文面で見分けているので、目安です。

実物で確かめたこと（codex-cli 0.171.0、Ubuntu 24.04 に上の設定を入れた PC）: 作業フォルダの外と `/tmp` への書き込みが失敗すること、`write` で許した場所には書けること、ネットワークが使えないこと、セッションのあとに実行の側がコミットすること、2 回目のセッションが 1 回目の会話を覚えていること（`resume`）、`--from` で渡した会話の続きになること（`fork`）。

### サンドボックスが動かない PC

`ws run` は、始める前に `codex sandbox -- true` で確かめます。動かない PC では始めずに、理由と直し方を表示します。

Ubuntu 23.10 以降は、権限のないユーザー名前空間を AppArmor で制限しているので、そのままでは動きません（`bwrap: loopback: Failed RTM_NEWADDR: Operation not permitted`）。Codex が使う bubblewrap にだけ許す設定を入れます（管理者権限が要ります。Codex の公式の手順）。

```bash
sudo apt update
sudo apt install bubblewrap apparmor-profiles apparmor-utils
sudo install -m 0644 /usr/share/apparmor/extra-profiles/bwrap-userns-restrict /etc/apparmor.d/bwrap-userns-restrict
sudo apparmor_parser -r /etc/apparmor.d/bwrap-userns-restrict
```

入れたあと、`codex sandbox -- true` が何も言わずに終われば使えます。
