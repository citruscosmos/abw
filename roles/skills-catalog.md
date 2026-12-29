# スキルカタログ

スキルを新規作成・昇格したときは、この表を更新する（`scripts/ws check` が未掲載のスキルを検出する）。

| 名前 | 説明 | 置き場所 |
| --- | --- | --- |
| session-start | 作業開始時に作業フォルダの状態（リモート差分、未コミットの変更、status.md）を確認し、状況を要約して次にやることへ着手する | roles/common/skills/session-start |
| session-end | 作業終了時に status.md 更新・ログ追記・秘密情報確認・コミット・push を行う | roles/common/skills/session-end |
| run-unattended | 人がいるセッションで指示を受けたあと、続きを無人実行（scripts/ws run）へ引き継ぐ | roles/common/skills/run-unattended |
