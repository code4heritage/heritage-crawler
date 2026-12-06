# 0032: README の件数表は週次のあとに App が PR で直す

## 状態

採用 (2026-12-06)。

README の件数表を週次で検査し、ずれを Issue に残すだけにしていた扱い
([Issue #37](https://github.com/code4heritage/heritage-crawler/issues/37)) を置き換える。
表を生成物にすること自体 (`render-readme`) は変えない。

## 文脈

README の件数表は書き出したデータから `heritage-crawler render-readme` で作る。
データは週次で動くので表も古くなるが、`data` は追跡していないため PR の CI では
確かめられない。そこで週次 (`weekly.yml`) が `render-readme --check` でずれを見て、
ずれていれば Issue「README の件数表がデータとずれている」に追記していた。

**検知は働いたが、直す人がいなかった。** [#114](https://github.com/code4heritage/heritage-crawler/issues/114)
は 2026-09-28 から毎週追記されたまま 10 週近く開いており、その間 README は
202 (登録美術品) を 40 件と書き続けた (実際は 14 件。26 件が
[0021](0021-record-removals-with-evidence.md) の手順で落ちていた)。
直したのは 2026-12-06 の手作業 ([#117](https://github.com/code4heritage/heritage-crawler/pull/117))。

直す手順は毎回同じで、判断が要らない — データリポジトリを並べて `render-readme` を
走らせ、差分を PR にするだけ。人に回す理由が無い。

自動化の前に立ちはだかる制約が 3 つある。

- **main の ruleset は PR 必須・署名付きコミット必須・必須チェック (`check-ok` /
  `pr-policy`)** で、bypass は置いていない
- **GITHUB_TOKEN で作った PR ではワークフローが起動しない** (GitHub の仕様)。
  必須チェックが永遠に揃わず、マージできない
- 手元の `git commit` で作ったコミットには署名が無い

## 決定

- **週次とは別のワークフロー `readme.yml` で作り直す。** 週次の完了
  (`workflow_run`) と手動 (`workflow_dispatch`) で走る。週次は 1 時間かかり相手先へも
  出るが、README の作り直しは public なデータリポジトリを clone するだけで済む。
  分けておけば README だけを手で試せ、README の失敗が週次の成否に混ざらない
- **ずれていれば PR にして auto-merge (squash) を掛ける。** 必須チェックは人の PR と
  同じものを通る。表の中身を人が見る価値は薄い — 正本はデータで、表はその写し
- **PR は org の GitHub App (`heritage-crawler-data-push`) のトークンで作る。**
  これでワークフローが起動する。トークンは `repositories: heritage-crawler`・
  `contents: write`・`pull_requests: write` に絞って発行する
- **コミットは contents API で作る。** App のトークンで API から作ったコミットは
  GitHub が署名するので、署名必須を満たす
- **ブランチ `chore/readme-counts` は毎回 main の先端へ付け直す。** 前の回の
  コミットに積むと、その間に main へ入った変更と食い違う。open な PR があれば
  作り直さずに更新するので、PR は積み上がらない
- **表が最新に戻ったら、残っている PR を閉じる。** 古い表で上書きしないため
- **直せなかったら、これまでと同じタイトルの Issue に追記する** (`report-issue.sh`)
- 手順は `scripts/open-readme-pr.sh` に置き、`gh` を身代わりにしたテスト
  (`scripts/test-open-readme-pr.sh`) を当てる

### 採らなかった案

- **main へ直接 push する。** ruleset に App の bypass を開けることになり、守りが
  README 以外にも効かなくなる。PR なら必須チェックを通る
- **週次の中で PR まで作る。** 週次の手順が長くなるうえ、README だけを試すために
  週次 (相手先へ出る) を走らせることになる
- **Issue のまま人に任せる。** 10 週放置された実績がある

## 影響

- 週次のあと、表がずれていれば bot の PR が立ち、チェックが通れば自動でマージされる。
  **README の件数表は最長でも 1 週遅れで追いつく**
- このリポジトリに bot のコミットが入るようになる。schedule の無活動停止
  (週次の `keepalive` ジョブ) は、データが動かない週にはコミットが無いので引き続き要る
- **App の設定が要る** (リポジトリの外。org の管理者が行う): Permissions に
  `Pull requests: Read and write` を足し、インストール先に heritage-crawler を足す
- **副作用として、週次のデータ用トークンも heritage-crawler へ `contents: write` を
  持つ。** あちらはリポジトリを絞らずに発行しているため (対応表の正本は
  `catalog.TARGET_DATASETS` で、YAML に書き写さない)。main は bypass の無い ruleset で
  守られているので、書けるのはブランチまでにとどまる
- 表の「指定件数」列は `catalog.TARGET_CATEGORIES` の定数で、この仕組みでは動かない
  (データから作っていない)
