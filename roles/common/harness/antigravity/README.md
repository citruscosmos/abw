# Antigravity

`agy` 1.5.14 で確かめた内容です（2026-11-22、個人の Google アカウントの無料プランでサインイン）。入出力の記録は `tests/fixtures/agy-1.5.14/` にあります。

## 作業に置くもの

| 場所 | 何か |
| --- | --- |
| `AGENTS.md` | Antigravity が自分で読む。中の `@` の行はたどらないので、その先の本文は開始時のフックが渡す |
| `.agents/hooks.json` | フック。`abw` という名前の下に、`hook start`（開始時）、`hook guard`（ツールの前）、`hook stop`（ターンの終わり） |
| `.agent/skills/<名前>/SKILL.md` | スキルの案内。名前と説明を持ち、本文の場所（`.claude/skills/<名前>/SKILL.md`）を伝える実体のファイル |

## 確かめたこと

- `.agents/hooks.json` は、いちばん上が「フックのまとまりの名前」で、その下がイベント名。開始時とターンの終わりは `{ "type": "command", "command": … }` を直接並べ、ツールの前は `{ "matcher": …, "hooks": [ … ] }` の形。
- フックは、そのフォルダが信頼済みのときだけ動く。信頼していないと、何も言わずに動かない。
- フックの入力は `conversationId`、`transcriptPath`、`cwd`、`workspacePaths`、`toolCall.name`、`toolCall.args` など。
- 開始時は `{"injectSteps":[{"systemMessage":{"systemMessage":…}}]}` が文脈に入る。
- ファイルを変えるツールは `write_file` と `edit_file` で、どちらも `args.Path` にパスが入る（公式の説明にある `write_to_file`、`TargetFile` とは違った）。`{"decision":"deny","reason":…}` で止まり、理由がエージェントに伝わる。
- ツールの前のフックは、止めるとき以外は何も返さない。何か返すと、Antigravity 自身の確認の代わりになってしまう。
- ターンの終わりは、`{"decision":"continue","reason":…}` を返すと、その文章を受けてエージェントが続ける。続きの中かどうかを示す `continuationActive` は付かなかったので、同じ内容を 2 度言わないことを橋渡しの側で確かめている（言った内容を、作業の `.git/ws-stop.<会話の id>` に置く）。
- 会話記録は `transcriptPath` にある（`~/.gemini/antigravity-cli/brain/<会話の id>/.system_generated/logs/transcript_full.jsonl`）。ユーザーの発言は `USER_INPUT` の `<USER_REQUEST>` の中。
- スキルは、フォルダも `SKILL.md` も実体のときだけ一覧に出る。リンクのフォルダ、リンクの `SKILL.md` は出ない。`.agent/skills/` の実体は出る。

## スキルの案内を作るもの

`link` が作ります。`scripts/ws link` のたびに、作業の `.claude/skills/` にあるスキル（ロールのスキルへのリンクと、作業のスキル）ごとに案内を作り直し、スキルがなくなった案内を消します。人が置いたフォルダには触りません。

環境のフォルダの案内（`.agent/skills/`）は、環境のスキルを足したり説明を変えたりしたあとに、リポジトリのルートで `roles/common/harness/antigravity/link "$PWD"` を実行して合わせます。合っていないと `scripts/ws check` が知らせます。

## 人が行うこと（初回）

- 作業フォルダを信頼する（しないとフックが動かない）。`/hooks` で、読み込まれたフックを確かめられる。一覧に出るのは `PreToolUse` と `Stop` の 2 つで、開始時のフック（`SessionStart`）は一覧に種類ごと出ない（出なくても動く。対話画面で確かめた）。

## シェルのコマンドによる変更

`hook guard` が止めるのは、ファイルを変えるツールだけです。シェルのコマンド（`run_command`）による変更は止めません。どのハーネスでも同じです。

## 無人実行（対応しない）

`unattended=no` にしています。Antigravity の提供元は、個人向けの契約では、`agy` をほかのアプリケーションの中に包んで使うことに対応していません（公式の FAQ。規約違反として、アカウントの停止がありうるとしています）。`scripts/ws run` が `agy -p` を呼ぶ形がこれに当たるかの線引きは示されていないので、対応していません。

人が `agy` を起動して使う分には、abw は作業フォルダに設定を置くだけで、`agy` を包みません。
