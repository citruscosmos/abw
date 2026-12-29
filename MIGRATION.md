# 移行の手引き

上流（abw）の更新のうち、取り込んだだけでは済まないものを、「どうだったら、何をする」の形でまとめたもの。環境・PC・既存の作業の側で手を入れることが書いてある。エージェントに「MIGRATION.md を読んで移行して」と頼めば実施できる。

## 進め方

- **新しく作った環境**: 作ったあとに足された節だけを見る（それより前の節は、作ったときに済んでいる）。
- **読むとき**: 上流を取り込んだあと（`git fetch upstream && git merge upstream/main`）。別の PC では、この環境のリポジトリを `git pull` して、このファイルが変わっていたとき。
- **条件は今の状態で判定する。** 当てはまらない項目は何もしない。済んだ項目は条件に当てはまらなくなるので、どこまで済んだか分からないときは、新しい節から全部確かめればよい。
- **対象は 3 つ。**
  - 環境: このリポジトリで 1 回。
  - PC: この環境を使う PC ごと。
  - 作業: `workspaces.txt` にあって手元にフォルダがある作業ごと。閉じた作業（4 列目に日付がある）は移行しない。開き直したときに移行する。
- **作業を移行する前に**、その作業で `git pull` する。未コミットの変更がある作業と、`.ai/status.md` の「作業中」にほかの環境の記載がある作業は飛ばして、ユーザーに伝える。
- **コミットする場所**: 作業の中の変更は、その作業のリポジトリでコミットして push する。環境の変更は、このリポジトリでコミットして push する。
- **聞くこと**: 「ユーザーに確かめる」と書いた項目だけを、全作業ぶんまとめて聞く。それ以外は聞かずに進める。
- **終わったと言える状態**: `scripts/ws check` が OK で、条件に当てはまる項目が残っていない。残したものは、理由と一緒にユーザーに伝えてある。作業ごとに、何を変えたかを報告してある。

## 2026-12: ロールの指示を分けて渡す

- Claude Code では、1 回に収まらないロールの指示を、続きとして分けて渡すようになった。「ロールの指示が長く」の警告は、分けても渡せないときだけ出る。
- 起動時に開き直す設定の `PATH` に、1 つのセッションの間だけのフォルダを書き込まなくなった。

| 対象 | どうだったら | 何をする |
| --- | --- | --- |
| 作業 | `.claude/settings.json` に `claude/hook start` があり、うしろに `1/3` が付いていない | `scripts/ws link --all` を実行し（開始時のフックが 3 つに分かれる）、変わった作業でコミットして push する。始まっているセッションには、次に開いたときから効く |
| PC | 起動時に開き直す設定に `rm-guard` を含むパスがある（`grep -l rm-guard ~/.config/systemd/user/abw-sessions-*.service`、cron なら `crontab -l`） | その環境で `scripts/ws sessions autostart on` をもう一度実行する |

## 2026-12: 公開前の見直しで直したもの

- `scripts/ws check` が、ロールに足したスキルが作業に届いていないことと、ロールの指示が長くてセッションの始めに渡らないことを、警告するようになった。
- 作業からは、どのハーネスでも `.roles/` を変えられなくなった。

| 対象 | どうだったら | 何をする |
| --- | --- | --- |
| 環境 | `scripts/ws check` が「ロールの指示が長く」と警告する | 環境のロールの指示から、関係するときだけ要る事実を `knowledge/` へ、手順をスキルへ移す。ルールだけが残っているなら、警告は残してよい（エージェントが最初に自分で読む）。警告を消すためにルールを消したり弱めたりしない |
| 作業 | `scripts/ws check` が「作業に届いていません」と警告する | `scripts/ws link --all` を実行し、変わった作業でコミットして push する |
| PC | 起動時に開き直す設定がこの環境で入っていて（`scripts/ws sessions` に「設定済み」と出る）、systemd の設定に `OOMPolicy` がない（`grep -L OOMPolicy ~/.config/systemd/user/abw-sessions-*[0-9].service` に出る） | `scripts/ws sessions autostart on` をもう一度実行する。動いているセッションには触れない。手で足した `OOMPolicy` のドロップインがあれば、要らなくなる |

## 2026-12: PC を入れ直したあとに、開いていたセッションをすべて開き直す

- `scripts/ws sessions` は、作業の tmux セッションだけでなく、この PC で開いているハーネスのセッションをすべて記録し、開き直す（環境のフォルダなど作業の外のもの、tmux の外のものも）。起動時の設定（`autostart on`）を入れてある PC では、取り込むとそのまま、こうなる。

| 対象 | どうだったら | 何をする |
| --- | --- | --- |
| PC | 起動時に開き直す設定が、この PC の 2 つ以上の環境で入っている（`systemctl --user list-timers 'abw-sessions-*'`、cron なら `crontab -l`） | 1 つの環境の設定で足りる（作業の外部ファイルの確認に自動で答えるのは、その環境の作業だけなので、作業を動かしている環境に残す）。どの環境に残すかをユーザーに確かめ、ほかの環境で `scripts/ws sessions autostart off` を実行する |

## 2026-12: 会話記録の終わりが欠けない

- Claude Code の会話記録の保存は、フックの 30 秒の制限で途中で切れなくなった。保存できていないところは、`ws close`・`ws retro`・`ws run` が保存し直す。この更新より前に終わったセッションの記録は、自動では直らない。

| 対象 | どうだったら | 何をする |
| --- | --- | --- |
| 作業（閉じた作業も） | 大きい会話記録（`.ai/sessions/` に `_<id>.part05` 以上がある）があり、元の会話がこの PC に残っている（`ls ~/.claude/projects/*/<id>.jsonl`） | その作業のフォルダで `.roles/common/plugins/hooks/save-transcript.sh <id> <元の会話のパス>` を実行し、`.ai/sessions/` をコミットして push する。欠けていなければ、何も変わらない |
| 作業 | `.ai/sessions/` に `*.tmp` が残っている | 途中で切れた保存の残り。消す（コミットされていれば `git rm`） |

## 2026-12: 作業の種類と品質基準

- 品質基準は、1 種類 1 ファイルになった（`roles/common/references/quality/<種類>.md`。作業からは `input/refs/common/quality/`）。種類は 12 に整理され、会社の実務（お金と記録、決まりと手続き、相手のある実務）、文書・連絡、運用が入った。`roles/common/references/quality-criteria.md` はなくなった。
- 作業の `AGENTS.md` の「目的と完了の条件」に「作業の種類」の行が入った。そこに書いた種類の基準が、セッションの始めに本文ごと渡される。

| 対象 | どうだったら | 何をする |
| --- | --- | --- |
| 環境 | 取り込みで `roles/common/references/quality-criteria.md` が衝突した（環境の側で基準を足していた） | 上流の削除を採る。環境で足した基準は、環境のロールの種類として書き直す（`roles/<この環境のロール>/references/quality/<名前>.md`。形は `roles/common/references/quality/README.md`） |
| 環境 | 環境のロール・スキル・知識が `quality-criteria.md` を指している | 指す先を `quality/<種類>.md` に直す（「エージェントへの指示」は `agent-instructions.md`、「知識」は `knowledge.md`） |
| 作業 | `AGENTS.md` に「作業の種類」の行がない | 何もしなくてよい。次のセッションの始めに知らされ、エージェントが行を足して種類を書く。先に済ませるなら、「目的と完了の条件」の「目的」の次に `- 作業の種類: <種類> <!-- ws:kinds -->` を足す |

## 2026-12: 使い終わった許可を「未整理」に残さない

- 1 回・1 つの対象に限った許可は、使い終わったら `.ai/decisions.md` の「未整理」から消す決まりになった。

| 対象 | どうだったら | 何をする |
| --- | --- | --- |
| 作業 | 「未整理」に、使い終わった 1 回・1 つの対象に限った許可がある | したことが `.ai/log/` にあるのを確かめて消す（なければ 1 行書いてから） |

## 2026-11: Claude Code がロールと知識を読むたびに止まらない

この更新で変わったこと:

- `scripts/ws link` が、作業の `.claude/settings.local.json`（git 管理外）に、環境の `roles/` と `knowledge/` を作業のディレクトリとして足し、そこへの変更を禁じるルールを足す。パスはその PC のものなので、PC ごとに書かれる。ほかの項目は残る。

### 作業

| どうだったら | 何をする |
| --- | --- |
| この PC の作業の `.claude/settings.local.json` に、環境の `roles/` がない（Claude Code が `.roles/` や `.knowledge/` を読むたびに許可を求める） | `scripts/ws link <folder>` を実行する。開いているセッションは、開き直すと効く |

## 2026-11: PC を入れ直したあとの作業のセッション

この更新で変わったこと:

- 作業の tmux セッションを記録し、PC を入れ直したあとに、前回の会話の続きで起動し直せる（`scripts/ws sessions`、スキル `ws-sessions`）。起動時に自動で行う設定は、PC ごとに入れる。
- Antigravity のフックが、作業の会話の id を作業の git の場所（`.git/ws-conversation.antigravity`）に残す。

### PC

| どうだったら | 何をする |
| --- | --- |
| この PC を入れ直したあとも、作業のセッションを開き直したい | `scripts/ws sessions autostart on` を実行する（ユーザーに確かめる。PC の設定を変える）。表示に `sudo loginctl enable-linger` が出たら、ユーザーに伝える |

## 2026-11: 作業の言語

この更新で変わったこと:

- 作業ごとに、エージェントが使う言語を決められる（`ws.conf` の `language`、`scripts/ws new --language`、作業の `.ai/language`）。既定は日本語。README の「作業の言語」。
- 作業の記録（`.ai/status.md`、`.ai/decisions.md`、`AGENTS.md`）の見出しに、言語によらない目印（`<!-- ws:next -->` など）が付いた。スクリプトは目印で節を見つける。目印のない見出しは、これまでどおり日本語の名前で読まれる。
- 「記載なし」として、丸かっこだけの行（`- (none)` など）も扱われる。

### 作業

| どうだったら | 何をする |
| --- | --- |
| `.ai/status.md` の見出しに `ws:` の目印がない | `scripts/ws link <folder>` を実行する（日本語の見出しに目印が付く） |
| その作業を日本語以外で進めたい | 上の目印が付いていることを確かめてから、作業の `.ai/language` に言語の名前を 1 行書く（ユーザーに確かめる）。次のセッションから、その言語で進む |

### 環境

| どうだったら | 何をする |
| --- | --- |
| この環境を日本語以外で使いたい | `scripts/ws language <言語>` を実行して、変更をコミットする（ユーザーに確かめる）。これから作る作業と、環境のフォルダでのセッション（振り返りの記録、環境の知識）がその言語になる |

### PC

| どうだったら | 何をする |
| --- | --- |
| その PC で Codex を使い、環境のフォルダのフックを承認してある | 開始時のフックのコマンドが変わった（`scripts/ws status --session`）ので、環境のフォルダで `/hooks` を開いて、もう一度承認する（ユーザーが行う） |

## 2026-11: Antigravity

この更新で変わったこと:

- Antigravity（Google の CLI、`agy`）で作業を進められる。作業に `.agents/hooks.json`（フック）と `.agent/skills/`（スキルの案内）が置かれる。無人実行（`scripts/ws run`）には対応しない。説明は `roles/common/harness/antigravity/README.md`。
- 環境のフォルダにも、Antigravity 用のスキルの案内（`.agent/skills/`）と開始時のフック（`.agents/hooks.json`）が入った。

### 作業

| どうだったら | 何をする |
| --- | --- |
| `.agents/hooks.json` か `.agent/skills/session-start/SKILL.md` がない | `scripts/ws link <folder>` を実行する |

### 環境

| どうだったら | 何をする |
| --- | --- |
| `scripts/ws check` が「Antigravity 用のファイルが、環境のスキルと合っていません」と言う（環境で足したスキルがあるとき） | このリポジトリのルートで `roles/common/harness/antigravity/link "$PWD"` を実行して、変更をコミットする |

### PC

| どうだったら | 何をする |
| --- | --- |
| その PC で Antigravity を使う | 作業フォルダを初めて `agy` で開いたときに、フォルダを信頼する（ユーザーが行う）。 |

## 2026-11: Codex

この更新で変わったこと:

- Codex（OpenAI の CLI）で作業を進められる。作業に `.codex/hooks.json`（フック）と `.agents/skills/`（スキルへのリンク）が置かれる。無人実行は `scripts/ws run <folder> --harness codex`。説明は `roles/common/harness/codex/README.md`。
- 環境のフォルダにも、Codex 用のスキルの置き場（`.agents/skills`）と開始時のフック（`.codex/hooks.json`）が入った。

### 作業

| どうだったら | 何をする |
| --- | --- |
| `.codex/hooks.json` か `.agents/skills/session-start` がない | `scripts/ws link <folder>` を実行する |

### PC

| どうだったら | 何をする |
| --- | --- |
| その PC で Codex を使う | 作業フォルダを初めて Codex で開いたときに、フォルダを信頼し、`/hooks` で作業のフックを確かめて承認する（ユーザーが行う）。 |
| その PC で Codex の無人実行を使い、`scripts/ws run <folder> --harness codex` が「Codex のサンドボックスが、この PC で動きません」と言う | 表示された手順（Ubuntu では、bubblewrap に AppArmor の許可を入れる）をユーザーに伝える。管理者権限が要るので、行うのはユーザー。 |

## 2026-11: ハーネスごとの違いを受け持つ層

この更新で変わったこと:

- ハーネスごとに違うもの（作業に置く設定、フックの入出力、無人実行の始め方、会話記録の読み方、その場での起動の手順）が、`roles/common/harness/<名前>/` にまとまった。`scripts/ws` と共通のスクリプトは、ハーネスの名前を知らない。説明は `roles/common/harness/README.md`。
- 場所が変わったもの:
  - `templates/project/.claude/settings.json`、`templates/project/CLAUDE.md` → `roles/common/harness/claude/files/`
  - `templates/project/opencode.json` → `roles/common/harness/opencode/files/`
  - `roles/common/plugins/opencode/workspace.ts` → `roles/common/harness/opencode/workspace.ts`
- Claude Code のフックは `roles/common/harness/claude/hook <場面>` になった。前の場所（`roles/common/plugins/hooks/session-start.sh` など）と、前の場所のプラグインへのリンクは、そのまま動く。
- `scripts/ws link` が、ハーネスが作業に置くファイルのうち、ないものを置く。
- `scripts/ws harness` が、対応しているハーネスと、この PC に入っているかを表示する。`scripts/ws run` は `--harness` でハーネスを選べる。

### 作業

| どうだったら | 何をする |
| --- | --- |
| `.opencode/plugins/workspace.ts` のリンクの先が `plugins/opencode/` を通る | `scripts/ws link <folder>` を実行する（リンクが張り直される） |
| `.claude/settings.json` に `plugins/hooks/session-start.sh`、`plugins/hooks/save-transcript.sh`、`plugins/hooks/guard-paths.sh`、`plugins/hooks/stop-reminder.sh` のどれかがある | そのコマンドを、順に `harness/claude/hook start`、`harness/claude/hook save`、`harness/claude/hook guard`、`harness/claude/hook stop` に書き換える（`.roles/common/` より前はそのまま）。その作業で足した設定は残す。フックのほかに何も足していなければ、`roles/common/harness/claude/files/.claude/settings.json` で置き換えてよい |

### 環境

| どうだったら | 何をする |
| --- | --- |
| 環境のロール、スキル、スクリプトが、上の「場所が変わったもの」の前の場所を名指ししている（`grep -rn "templates/project/.claude\|templates/project/opencode.json\|templates/project/CLAUDE.md\|plugins/opencode" roles .claude scripts`） | 新しい場所に書き換える |

## 2026-11: 無人実行

この更新で変わったこと:

- `scripts/ws run` が、作業を人がいない状態で進める（やることが残らなくなるまで、最大 5 セッション）。無人のセッションに許すことは `roles/<ロール>/unattended.allow` に書く。README の「無人実行」。
- 作業のセッションから無人実行へ引き継ぐスキル `run-unattended` が、共通ロールに入った。

### 作業

| どうだったら | 何をする |
| --- | --- |
| `.claude/skills/run-unattended` がない | `scripts/ws link <folder>` を実行する（スキルへのリンクが張られる） |

### 環境

| どうだったら | 何をする |
| --- | --- |
| 無人実行で、既定にない操作（push、作業フォルダの外の変更、テストの実行など）を許したい | ユーザーに確かめた上で、環境のロールに `unattended.allow` を置く（書き方は `roles/common/unattended.allow` の先頭）。使わないなら何もしない |

## 2026-11: 作業の一覧とユーザー待ち

この更新で変わったこと:

- 作業の `.ai/status.md` に「ユーザー待ち」の節ができた。ユーザーの答え・判断・作業を待っていることを書く。
- `scripts/ws list` が、開いている作業をまとめて表示する（今の状態、ユーザー待ち、次にやること、止まっている作業）。`scripts/ws status` は、ユーザー待ちの作業と止まっている作業の件数を知らせる。節のない作業は、ユーザー待ちなしとして扱われる。

### 作業

| どうだったら | 何をする |
| --- | --- |
| `.ai/status.md` に「ユーザー待ち」の節がない | 「作業中」の節の次に足す（`templates/project/.ai/status.md` と同じ見出しと説明。待っていることがなければ `- なし`）。「今の状態」や「次にやること」に、ユーザーの答え・判断・作業を待っている項目があれば、そこへ移す。 |
| `scripts/ws list` が、その作業を「作業中」のまま止まっていると表示する | その作業のログと git の履歴で、ほかの環境で作業中なのか、終了処理が漏れたのかを確かめる。漏れなら「作業中」の行を消す。分からないときは、ユーザーに確かめる。 |

## 2026-11: 環境の知識

この更新で変わったこと:

- 作業をまたいで残す事実の置き場（`knowledge/`）ができた。作業からは `.knowledge/` として読め、セッションの開始時に一覧が表示される。作業の中からは変更できず、振り返りがページに反映する。形は `knowledge/README.md`、満たすことは品質基準の「知識」にある。
- 振り返りの行き先に「環境の知識」が増えた。毎回守ることは環境のロール、関係するときだけ要る事実は環境の知識。

### 環境

| どうだったら | 何をする |
| --- | --- |
| 環境のロールの `instructions.md` に、毎回は要らない事実（特定のシステム・道具・相手先のこと、つまずきの原因と直し方）が入っている | `knowledge/` のページへ移す。毎回守ることだけをロールに残す。 |
| `knowledge/` にページがなく、これまでの作業（閉じた作業を含む）から知識を拾ったことが `retro/` の記録にもない | 振り返り（`ws-retro` スキル）で、各作業の `.ai/log/` と `.ai/decisions.md` から、次の作業でも要る事実を拾ってページにする。手元にない作業は `scripts/ws clone <folder>` で取ってくる。一度に全部でなくてよい。見た作業と残した作業を、振り返りの記録（`retro/`）に書く。 |

### 作業

| どうだったら | 何をする |
| --- | --- |
| `.knowledge` がない | このリポジトリのルートで `scripts/ws link <フォルダ>`。 |

## 2026-11: 見直しと、エージェントを分ける記載

この更新で変わったこと:

- 共通ルールと品質基準から、レビューを別のエージェントに任せると読める記載をなくした。共通ルールの「品質基準」は、やり方ではなく、結果がどうなっているかを書く形になった。成果物と判断の責任は、一部をほかのエージェントやツールに任せても、作業の全体を知っているエージェントにある。
- 品質基準（`roles/common/references/quality-criteria.md`）に、「エージェントへの指示」の種類が増えた。

### 環境

| どうだったら | 何をする |
| --- | --- |
| 環境のロールやスキルに、工程ごとに、またはレビューのためにエージェントを分けると決めた記載がある（例: 「レビューは別のエージェントに任せる」「調査は必ずサブエージェントで行う」） | 分けるかどうかは決めずに、結果が満たすことを書く形に直す。分けたほうが結果が良いと確かめてある場合は、そのままでよい。分からないときは、ユーザーに確かめる。 |

## 2026-11: 作業の目的と任されたこと、振り返り、作業の終わり

この更新で変わったこと:

- 作業ごとに、目的・完了の条件・作業対象のリポジトリを `AGENTS.md` に書く。
- ユーザーが任せたこと・決めたことは `.ai/decisions.md` に書き、セッションの最初に読み込む。
- 共通ルールが「進め方・品質基準・取り決め」に分かれた。元に戻せて作業の範囲で済むことは、聞かずに進める。`input/` は、新しいファイルの追加だけできる。
- 振り返りの時期を `scripts/ws status` が知らせる。
- 作業を閉じる・名前を変える・消すコマンドができた（`workspaces.txt` に 4 列目が増えた）。

### 環境

| どうだったら | 何をする |
| --- | --- |
| 取り込みで、ルートの `.claude/settings.json` が衝突した（環境の側に同じファイルがあった） | 両方を残す。環境の側の設定に、上流の `hooks.SessionStart`（`scripts/ws status` を実行する）を足す。 |
| 環境のロール（`roles/<ロール>/instructions.md` とスキル）に、共通ルール（`roles/common/instructions.md`）と同じことが書いてある | 環境のロールから消す。 |
| 環境のロールに、共通ルールと食い違うことが書いてある（例: 「`input/` には書き込まない」「進める前に必ず確認する」「決定事項は status.md に書く」） | 環境の決まりとして残すかを、ユーザーに確かめる。残さないものは消す。 |
| `scripts/ws check` が「workspaces.txt にありません」と警告するフォルダがある | 名前を変えた作業なら `scripts/ws rename <フォルダ> <新しい名前>`（一覧が新しい名前になっていれば、フォルダだけが変わる）。そうでなければ、一覧に足す（行を足して `scripts/ws link <フォルダ>`）か消す（`scripts/ws remove <フォルダ>`）かを、ユーザーに確かめる。 |
| `scripts/ws check` が「手元にフォルダがなく、リモートもありません」と警告する行がある | ほかの PC にフォルダが残っていないかを、ユーザーに確かめる。残っていなければ `scripts/ws remove <フォルダ> --forget`。 |
| もう終わっている作業が、閉じられないまま残っている（`.ai/status.md` が完了と言っている、長く更新がない） | 候補を挙げて、ユーザーに確かめる。終わっていれば `scripts/ws close <フォルダ>`。 |
| 環境のロールやスキルが、作業を「案件」「プロジェクト」と呼んでいる | 「作業」に直す。直さなくても動く。 |

### PC

| どうだったら | 何をする |
| --- | --- |
| この環境を複数の PC で使っている | 最初に `scripts/ws close` を使う前に、すべての PC でこの環境のリポジトリを `git pull` する。古い `scripts/ws` は、4 列ある行を `ws check` でエラーにする。 |
| `scripts/ws check` が OpenCode の版を警告する | OpenCode を 2.0 以上にする。 |

### 作業

上から順に実施する。

| どうだったら | 何をする |
| --- | --- |
| どの作業でも | このリポジトリのルートで `scripts/ws link <フォルダ>` を実行する（リモートのない作業は `git pull` を飛ばす）。`.ai/decisions.md` が作られ、`AGENTS.md` の先頭ブロックと `opencode.json` の読み込み記述、ロールへのリンクが今の形になる。 |
| `ws link` が「ws:roles マーカーがありません」と言う | `AGENTS.md` の先頭に `<!-- ws:roles:begin -->` と `<!-- ws:roles:end -->` の 2 行を足して、もう一度実行する。 |
| `.gitignore` に `repos/` の行がない | 足す。 |
| `AGENTS.md` に「完了の条件」がない、または目的が空（セッション開始時の報告に「AGENTS.md の目的が空です」と出る） | 元の「案件固有の情報」の節を、今のテンプレート（`templates/project/AGENTS.md`）の「目的と完了の条件」に書き直す。見出しもテンプレートに合わせる。目的は元の記述から、完了の条件は最初の依頼・`.ai/status.md`・ログから書く。読み取れないときは、ユーザーに確かめる。元の節にあったほかの情報（クライアント、期限、関係者、注意事項）は消さずに、「制約・注意」か「この作業だけのルール」に移す。 |
| `AGENTS.md` に「作業対象のリポジトリ」の節がない | 節を足す。この作業で変更するリポジトリがあれば、URL と今の置き場所を書く。場所は動かさない（サブモジュールも、作業フォルダの外のクローンも、そのままでよい）。なければ「なし」と書く。作業フォルダの中にあるかは、`.roles/common/plugins/work-state start` の「作業対象のリポジトリ」の行で分かる。 |
| 作業フォルダの中のクローンが、`git status` に未追跡として出る | その場所を `.gitignore` に足す。 |
| `.ai/status.md` に「決定事項」の節がある | 内容を `.ai/decisions.md` に移して、節を消す。この作業だけのものは「この作業だけ」へ、ほかの作業でも使えそうなものは「未整理」へ。経過の記録は `.ai/log/` に残っていれば移さない。 |
| `.ai/status.md` の題が「案件ステータス」 | 「作業の状態」に直す。直さなくても動く。 |
| `AGENTS.md` に、ユーザーが任せたこと（「聞かずに進めてよい」「マージしてよい」など）が書いてある | そのままでよい。次に書き足すときから `.ai/decisions.md` に書く。 |

移行のあとに `scripts/ws status` が「振り返りの時期です」と表示したら、移行とは別に、振り返りをする（スキル `ws-retro`）。

## この文書に書き足すとき（上流を変更する人へ）

- 環境・PC・既存の作業の側で手を入れる必要がある変更は、同じ PR でここに項目を足す。`templates/project/` の変更、`workspaces.txt` の形式、必要なツールや版、共通ルールの決まりの変更が当たる。
- 条件は、今の状態から判定できる形で書く（ファイルの有無、コマンドの出力）。「前の版から来た場合」とは書かない。
- 新しい節を上に足す。どの環境にも当てはまらなくなった節は消す。
