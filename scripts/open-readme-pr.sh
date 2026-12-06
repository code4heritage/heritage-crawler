#!/usr/bin/env bash
# 作り直した README を PR にして auto-merge を掛ける。readme.yml から使う (ADR 0032)。
#
# 呼ぶ前に `heritage-crawler render-readme` で作業ツリーの README を書き直しておく。
# 作業ツリーと HEAD の差で「直す必要があるか」を決める。
#
# - **差がある**: ブランチを HEAD へ付け直し、README を contents API でコミットする。
#   open な PR が無ければ作り、auto-merge (squash) を掛ける
# - **差が無い**: 前の回の PR が open で残っていれば閉じる (表が最新に戻ったので
#   取り込む理由が無い。放っておくと古い表で上書きしかねない)
#
# **コミットは git ではなく contents API で作る。** main の ruleset は署名付き
# コミットを求めており、App のトークンで API から作ったコミットは GitHub が署名する。
# 手元の git で作ると署名が無く、PR がマージできない。
#
# **ブランチは毎回 HEAD へ付け直す** (force)。前の回のコミットに積むと、その間に
# main へ入った変更と食い違う。ruleset は main にしか掛かっていない。
#
# **ワークフローの YAML に書かない**のは、テストを当てたいため (`test-open-readme-pr.sh`)。
#
# 使い方: open-readme-pr.sh <README のパス>
# 環境変数: GH_REPO (owner/name)・GH_TOKEN (PR を作れる App のトークン)・RUN_URL (任意)
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "使い方: $0 <README のパス>" >&2
  exit 2
fi

readme=$1
: "${GH_REPO:?GH_REPO (owner/name) が要る}"

if [ ! -f "$readme" ]; then
  echo "README が無い: ${readme}" >&2
  exit 2
fi

branch=chore/readme-counts
title="docs: README の件数表を最新のデータに合わせる"
path=$(git ls-files --full-name -- "$readme")

pr=$(gh pr list --head "$branch" --base main --state open --json number \
  --jq '.[0].number // empty')

if git diff --quiet -- "$readme"; then
  if [ -n "$pr" ]; then
    gh pr close "$pr" --delete-branch \
      --comment "README の件数表は main のままで最新のデータと一致したので閉じる。${RUN_URL:-}"
    echo "表は最新。残っていた PR #${pr} を閉じた"
  else
    echo "表は最新。PR は要らない"
  fi
  exit 0
fi

head=$(git rev-parse HEAD)
if gh api "repos/${GH_REPO}/git/ref/heads/${branch}" >/dev/null 2>&1; then
  gh api -X PATCH "repos/${GH_REPO}/git/refs/heads/${branch}" \
    -f sha="$head" -F force=true >/dev/null
else
  gh api -X POST "repos/${GH_REPO}/git/refs" \
    -f ref="refs/heads/${branch}" -f sha="$head" >/dev/null
fi

# contents API は置き換える前のファイルの blob sha を要る (取り違えると 409)。
blob=$(git rev-parse "HEAD:${path}")
payload=$(mktemp)
trap 'rm -f "$payload"' EXIT
jq -n \
  --arg message "$title" \
  --arg content "$(base64 <"$readme" | tr -d '\n')" \
  --arg sha "$blob" \
  --arg branch "$branch" \
  '{message: $message, content: $content, sha: $sha, branch: $branch}' >"$payload"
gh api -X PUT "repos/${GH_REPO}/contents/${path}" --input "$payload" >/dev/null

if [ -z "$pr" ]; then
  body=$(mktemp)
  trap 'rm -f "$payload" "$body"' EXIT
  {
    echo "週次の差分更新でデータが変わったので、README の件数表を作り直した。"
    echo "\`heritage-crawler render-readme\` の出力をそのままコミットしている (手で書いたところは無い)。"
    echo
    echo "必須チェックが通れば auto-merge で取り込まれる (ADR 0032)。"
    if [ -n "${RUN_URL:-}" ]; then
      echo
      echo "実行: ${RUN_URL}"
    fi
  } >"$body"
  pr=$(gh pr create --head "$branch" --base main --title "$title" --body-file "$body")
  echo "PR を作った: ${pr}"
else
  echo "既存の PR #${pr} を最新の表で更新した"
fi

gh pr merge "$pr" --auto --squash
