#!/usr/bin/env bash
# open-readme-pr.sh の挙動テスト。CI から実行される。
#
# **GitHub へは出ない。** `gh` を身代わりに差し替え、何を呼んだかだけを見る。
# README は手元の使い捨て git リポジトリに置く。
#
# 見張りたいのは 4 つ。**表がずれたら PR を作って auto-merge を掛ける**、**PR が
# 残っていれば作り直さず更新する** (毎週 PR が積み上がらない)、**表が最新に戻ったら
# 残った PR を閉じる** (古い表で上書きしない)、**コミットは API で作り、置き換える前の
# blob を渡す** (署名必須の main に入れるため。sha を取り違えると 409)。
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
target="$here/open-readme-pr.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failed=0

mkdir -p "$work/bin"
# 身代わりの gh。pr list は $GH_FAKE_PRS を返し、ブランチの有無は $GH_FAKE_BRANCH で
# 決める。PUT の本文は $work/payload.json に写す。呼ばれた記録は 1 行ずつ残す。
cat >"$work/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$GH_FAKE_CALLS"
case "$1 $2" in
  "pr list") cat "$GH_FAKE_PRS" | jq -r '.[0].number // empty' ;;
  "pr create") echo "https://github.com/owner/repo/pull/9" ;;
  "api repos/owner/repo/git/ref/heads/chore/readme-counts")
    [ "$GH_FAKE_BRANCH" = "yes" ] || exit 1 ;;
esac
if [ "$1" = "api" ] && [ "$3" = "PUT" ]; then
  # --input の次がファイル
  while [ "$#" -gt 0 ]; do
    if [ "$1" = "--input" ]; then cp "$2" "$GH_FAKE_PAYLOAD"; fi
    shift
  done
fi
exit 0
SH
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH"
export GH_FAKE_PRS="$work/prs.json"
export GH_FAKE_CALLS="$work/calls.txt"
export GH_FAKE_PAYLOAD="$work/payload.json"
export GH_REPO=owner/repo GH_TOKEN=dummy RUN_URL="https://example.invalid/run/1"

repo="$work/repo"
git init --quiet "$repo"
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit --quiet --allow-empty -m init
echo "古い表" >"$repo/README.md"
git -C "$repo" add README.md
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit --quiet -m readme
head=$(git -C "$repo" rev-parse HEAD)
blob=$(git -C "$repo" rev-parse HEAD:README.md)

run() {
  : >"$GH_FAKE_CALLS"
  rm -f "$GH_FAKE_PAYLOAD"
  (cd "$repo" && bash "$target" README.md >/dev/null 2>&1)
}

called() {
  local label=$1 pattern=$2
  if ! grep -qF -- "$pattern" "$GH_FAKE_CALLS"; then
    echo "NG: ${label} で「${pattern}」が呼ばれていない" >&2
    failed=1
  fi
}

not_called() {
  local label=$1 pattern=$2
  if grep -qF -- "$pattern" "$GH_FAKE_CALLS"; then
    echo "NG: ${label} で「${pattern}」を呼んではいけない" >&2
    failed=1
  fi
}

# 表がずれた・PR もブランチも無い → ブランチを作り、API でコミットし、PR を作って auto-merge
echo "新しい表" >"$repo/README.md"
echo '[]' >"$GH_FAKE_PRS"
GH_FAKE_BRANCH=no run || { echo "NG: 新規作成が失敗した" >&2; failed=1; }
called "新規" "api -X POST repos/owner/repo/git/refs -f ref=refs/heads/chore/readme-counts -f sha=${head}"
called "新規" "api -X PUT repos/owner/repo/contents/README.md --input"
called "新規" "pr create --head chore/readme-counts --base main"
called "新規" "pr merge https://github.com/owner/repo/pull/9 --auto --squash"
not_called "新規" "pr close"
if [ -f "$GH_FAKE_PAYLOAD" ]; then
  got_sha=$(jq -r .sha "$GH_FAKE_PAYLOAD")
  got_branch=$(jq -r .branch "$GH_FAKE_PAYLOAD")
  got_content=$(jq -r .content "$GH_FAKE_PAYLOAD" | base64 --decode)
  [ "$got_sha" = "$blob" ] || { echo "NG: PUT の sha が ${blob} でなく ${got_sha}" >&2; failed=1; }
  [ "$got_branch" = "chore/readme-counts" ] || { echo "NG: PUT のブランチが ${got_branch}" >&2; failed=1; }
  [ "$got_content" = "新しい表" ] || { echo "NG: PUT の中身が「${got_content}」" >&2; failed=1; }
else
  echo "NG: 新規で PUT の本文が渡っていない" >&2
  failed=1
fi

# 表がずれた・前の回の PR が残っている → ブランチを付け直して更新。PR は作らない
echo '[{"number": 5}]' >"$GH_FAKE_PRS"
GH_FAKE_BRANCH=yes run || { echo "NG: 更新が失敗した" >&2; failed=1; }
called "更新" "api -X PATCH repos/owner/repo/git/refs/heads/chore/readme-counts -f sha=${head} -F force=true"
called "更新" "api -X PUT repos/owner/repo/contents/README.md --input"
called "更新" "pr merge 5 --auto --squash"
not_called "更新" "pr create"
not_called "更新" "git/refs -f ref="

# 表が最新・PR が残っている → 閉じる。コミットはしない
git -C "$repo" checkout --quiet -- README.md
echo '[{"number": 5}]' >"$GH_FAKE_PRS"
GH_FAKE_BRANCH=yes run || { echo "NG: 閉じる回が失敗した" >&2; failed=1; }
called "閉じる" "pr close 5 --delete-branch"
not_called "閉じる" "contents/README.md"
not_called "閉じる" "pr merge"

# 表が最新・PR も無い → 何もしない
echo '[]' >"$GH_FAKE_PRS"
GH_FAKE_BRANCH=no run || { echo "NG: 何もしない回が失敗した" >&2; failed=1; }
not_called "何もしない" "pr close"
not_called "何もしない" "contents/README.md"
not_called "何もしない" "pr create"

# 引数が足りなければ使い方を出して落ちる
(cd "$repo" && bash "$target" >/dev/null 2>&1)
if [ $? -ne 2 ]; then
  echo "NG: 引数不足は exit 2 を期待した" >&2
  failed=1
fi

if [ "$failed" -eq 0 ]; then
  echo "OK: open-readme-pr.sh は期待どおり"
fi
exit "$failed"
