# Security / セキュリティ

## Reporting a problem

Please do not open a public issue. Use **Report a vulnerability** on the Security tab of [citruscosmos/abw](https://github.com/citruscosmos/abw/security) (a private report). Say what can happen, how to reproduce it, and the harness and OS. Leave out real secrets and the contents of your own works.

abw is maintained by one person, without a promised response time. Fixes go to `main`; only the newest `main` is supported.

Worth reporting: getting around the limits of unattended runs, running code from a work folder without permission, secrets left in saved transcripts although a rule should have caught them, writing outside the work folder.

Known limits, stated in the [README](README.en.md#what-to-watch-out-for): the safeguards are not a sandbox, reading is not limited, and masking finds only what a rule matches.

## 問題を知らせる

公開の issue には書かず、[citruscosmos/abw](https://github.com/citruscosmos/abw/security) の Security タブの **Report a vulnerability**（非公開の報告）を使ってください。何が起きうるか、再現の方法、ハーネスと OS を書いてください。本物の秘密情報や、ご自分の作業の中身は書かないでください。

abw は 1 人で保守していて、返答の時期は約束できません。修正は `main` に入ります。対象は最新の `main` だけです。

知らせてほしいもの: 無人実行の制限を越えられる、作業フォルダのコードが許可なく動く、ルールに当たるはずの秘密情報が会話記録に残る、作業フォルダの外に書ける。

[README](README.md#使うときに気をつけること) に書いてある限界: 守りの仕組みはサンドボックスではない、読むことは制限していない、伏せ字はルールに当たるものだけ。
