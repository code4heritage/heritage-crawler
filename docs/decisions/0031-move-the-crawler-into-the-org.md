# 0031: クローラー本体も code4heritage org に置く

## 状態

承認済み (2026-12-06)。
[0001](0001-split-repositories-by-heritage-type.md) のうち、クローラー本体を
個人アカウントで管理する点を置換する (データリポジトリの管理主体は
[0009](0009-output-to-existing-per-type-repositories.md) が既に org へ移している)。

## 文脈

[0001](0001-split-repositories-by-heritage-type.md) は、このリポジトリを
2026-08-11 に `code4heritage` org から個人アカウントへ移した。理由は
**Free プランの org では private リポジトリに ruleset (main 保護・PR 必須) と
auto-merge が使えない**ことで、当時このリポジトリは private だった。

その後の経過で前提が変わった。

- **このリポジトリは public になった。** Free プランの org でも public リポジトリなら
  ruleset と auto-merge は使える。org を離れた理由はもう成り立たない
- **データとサイトは org にある。** データリポジトリ 26 個 ([0025](0025-crawl-every-category.md))・
  閲覧サイトと配布の heritages ([0015](0015-single-cross-type-site-on-pages.md) /
  [0019](0019-distribute-archives-through-releases.md)) は `code4heritage` 配下で、
  個人アカウントにあるのはクローラーだけだった。`docs/pipeline.md` が「3 つの持ち場」
  として 1 枚にまとめている構成が、置き場では 2 か所に割れていた
- **相手先への名乗りが個人のリポジトリだった。** User-Agent の連絡先
  (`http.DEFAULT_CONTACT`) はこのリポジトリの URL で、公共サイトへ名乗るのが
  プロジェクトではなく個人になっていた
- **書き込みの資格情報は既に org のものだった。** 週次の push と heritages の起動は
  org の GitHub App のトークンで行っており ([0019](0019-distribute-archives-through-releases.md) /
  [0020](0020-check-weekly-by-diffing-the-ledger-csv.md))、クローラーの所在には依存しない

## 決定

**クローラー本体を `code4heritage/heritage-crawler` へ移す** (2026-12-06 transfer 実施)。
リポジトリ内のリンクと User-Agent の連絡先も新しい所在へ書き換える。

移転で引き継がれたもの (移転直後に確認):

- Actions の secret (`DATA_PUSH_CLIENT_ID` / `DATA_PUSH_PRIVATE_KEY`)
- ruleset `main-protection` (必須チェック `check-ok` / `pr-policy` を含む)
- ワークフローの有効状態・auto-merge などのリポジトリ設定・非公開の脆弱性報告

secret scanning と push 保護は移転後に無効の状態だったので有効にした。

## 影響

- 旧 URL (`shinyaoguri/heritage-crawler`) は GitHub のリダイレクトで届くが、
  **個人アカウントに同名のリポジトリを作るとリダイレクトが切れる**。リポジトリ内の
  リンクはこの ADR と同じ変更で書き換えた。過去の ADR の文脈に残る
  「個人アカウント」の記述は当時の経緯としてそのまま残す
- 週次 (`weekly.yml`) のトークン発行は `owner: code4heritage` を指定しているので変更は
  要らない。keepalive は `GITHUB_REPOSITORY` から組み立てるので新しい所在に追従する
- secret は今のところリポジトリ単位のまま。org の secret へ寄せるかは別に判断する
