#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Self-test for merge-bump-pr.sh and report-bump.sh (XEN-690). No network: a fake gh.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; failn=0
repo=Krateos-BV/homebrew-xenia-talk
branch=bump/xenia-files-26.12.31
head=aaaa
old=$(printf '%064x' 1); new=$(printf '%064x' 2)

mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
	*'pulls?head='*) cat "$T/prs.json" ;;
	*'/files?'*) cat "$T/files.json" ;;
	*'/releases/latest'*) echo "${LATEST:-v26.12.31}" ;;
	*'/merge '*) [ "${MERGE_FAILS:-}" = yes ] && exit 1; echo merge >> "$T/calls" ;;
	*'/dispatches'*) [ "${DISPATCH_FAILS:-}" = yes ] && exit 1; echo dispatch >> "$T/calls" ;;
	*'/issues?state=open'*) cat "$T/issues.json" ;;
	*'/comments '*) echo comment >> "$T/calls" ;;
	*'/issues '*) echo issue >> "$T/calls" ;;
	*) echo "unexpected gh call: $*" >&2; exit 9 ;;
esac
GH
chmod +x "$tmp/bin/gh"

pr() { jq -n --arg s "${1:-open}" --arg u "${2:-github-actions[bot]}" --arg h "${3:-$head}" --arg r "${4:-$repo}" \
	'[{number:1, state:$s, user:{login:$u}, head:{sha:$h, repo:{full_name:$r}}}]'; }
patch="@@ -1,4 +1,4 @@
 cask \"xenia-files\" do
-  version \"26.12.24\"
-  sha256 \"$old\"
+  version \"26.12.31\"
+  sha256 \"$new\""
files() { jq -n --arg p "${1:-$patch}" --arg f "${2:-Casks/xenia-files.rb}" '[{status:"modified", filename:$f, patch:$p}]'; }

check() { # <name> <ok|fail> <expected writes> <rc>
	local got=ok did; [ "$4" -eq 0 ] || got=fail; did=$(paste -sd, "$tmp/calls")
	if [ "$got" = "$2" ] && [ "$did" = "$3" ]; then echo "PASS $1"; pass=$((pass+1))
	else echo "FAIL $1 (rc=$4 writes='$did')"; sed 's/^/    /' "$tmp/log"; failn=$((failn+1)); fi
}

# merge <name> <ok|fail> <writes> [env assignments...]  (PRS / FILES override the fixtures)
merge() {
	local name="$1" want="$2" writes="$3"; shift 3
	: > "$tmp/calls"; printf '%s' "${PRS:-$(pr)}" > "$tmp/prs.json"; printf '%s' "${FILES:-$(files)}" > "$tmp/files.json"
	env PATH="$tmp/bin:$PATH" T="$tmp" BRANCH="$branch" HEAD_SHA="$head" CHANGES_RESULT=success \
		FILES_RESULT=success TALK_RESULT=skipped GITHUB_REPOSITORY="$repo" "$@" "$here/merge-bump-pr.sh" >"$tmp/log" 2>&1
	check "$name" "$want" "$writes" $?
}

merge "green bump merges"                        ok   merge
merge "own check failed"                         fail "" FILES_RESULT=failure
merge "own check skipped is not a pass"          fail "" FILES_RESULT=skipped
merge "own check got no runner"                  fail "" FILES_RESULT=cancelled
merge "other check failed"                       fail "" TALK_RESULT=failure
merge "cask selection failed"                    fail "" CHANGES_RESULT=failure
merge "other branch name"                        fail "" BRANCH=bump/other-26.12.31
PRS='[]' merge "no PR"                           fail ""
PRS="$(pr closed)" merge "closed PR is left"     ok   ""
PRS="$(pr open someone)" merge "another author"  fail ""
PRS="$(pr open 'github-actions[bot]' bbbb)" merge "head moved" fail ""
PRS="$(pr open 'github-actions[bot]' aaaa x/y)" merge "from a fork" fail ""
FILES="$(files "$patch" README.md)" merge "another file" fail ""
FILES="$(files "$patch
+  url \"https://evil.example/x.dmg\"")" merge "extra line" fail ""
FILES="$(files "${patch//sha256 \"$new\"/url \"x\"}")" merge "url instead of sha256" fail ""
merge "version differs from the branch"          fail "" BRANCH=bump/xenia-files-26.12.30
merge "release superseded or held: left open"    ok   "" LATEST=v26.12.24
merge "GitHub refuses the merge"                 fail "" MERGE_FAILS=yes

# report <name> <writes> <open issues JSON> [env assignments...]
report() {
	local name="$1" writes="$2"; : > "$tmp/calls"; printf '%s' "$3" > "$tmp/issues.json"; shift 3
	env PATH="$tmp/bin:$PATH" T="$tmp" BRANCH="$branch" ATTEMPT=1 RUN_URL=https://example/run ASSIGNEE=someone \
		GITHUB_REPOSITORY="$repo" "$@" "$here/report-bump.sh" >"$tmp/log" 2>&1
	check "$name" ok "$writes" $?
}
same='[{"number":5,"title":"Cask bump did not merge: xenia-files-26.12.31"}]'
report "first failure retries"            dispatch '[]'
report "second failure opens an issue"    issue    '[]'    ATTEMPT=2
report "retry cannot start: issue"        issue    '[]'    DISPATCH_FAILS=yes
report "open issue gets a comment"        comment  "$same" ATTEMPT=2

echo "$pass passed, $failn failed"; [ "$failn" -eq 0 ]
