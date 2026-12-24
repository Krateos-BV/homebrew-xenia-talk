#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Self-test for open-bump-pr.sh (XEN-533). No network: a local bare remote and a fake gh.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; failn=0
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=push.negotiate GIT_CONFIG_VALUE_0=false
sha=$(printf '%064x' 7)
branch=bump/xenia-files-26.12.1

mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$*" in
	*'pulls?head='*) [ "${LIST_FAILS:-}" = yes ] && exit 1; cat "$PRS" ;;
	*'/dispatches'*) echo dispatch >> "$CALLS" ;;
	*'/pulls '*) [ "${CREATE_FAILS:-}" = yes ] && { echo "GitHub Actions is not permitted to create pull requests" >&2; exit 1; }
		echo create >> "$CALLS"; echo https://example/pull/1 ;;
	*) echo "unexpected gh call: $*" >&2; exit 9 ;;
esac
GH
chmod +x "$tmp/bin/gh"

cask() { printf 'cask "xenia-files" do\n  version "%s"\n  sha256 "%s"\nend\n' "$1" "$2"; }
g() { git -c user.name=t -c user.email=t@t "$@"; }

# setup <none|good|stale>: a remote with main, optionally a pushed bump branch,
# and a fresh checkout of main holding the bumped cask (as bump-cask.sh leaves it).
setup() {
	rm -rf "$tmp/remote" "$tmp/seed" "$tmp/w"
	git init -q --bare -b main "$tmp/remote"
	git clone -q "$tmp/remote" "$tmp/seed" 2>/dev/null
	( cd "$tmp/seed" && git checkout -qb main && mkdir Casks && cask 26.11.19 "$(printf '%064x' 1)" > Casks/xenia-files.rb \
	  && g add . && g commit -qm i && git push -q origin main
	  if [ "$1" != none ]; then
		git checkout -qb "$branch"
		if [ "$1" = good ]; then cask 26.12.1 "$sha"; else cask 26.12.1 "$(printf '%064x' 8)"; fi > Casks/xenia-files.rb
		g commit -qam b && git push -q origin "$branch"
	  fi )
	git clone -q --depth=1 "file://$tmp/remote" "$tmp/w"
	cask 26.12.1 "$sha" > "$tmp/w/Casks/xenia-files.rb"
}

# run <name> <ok|fail> <expected gh writes> <branch state> <PR list JSON> [env assignments...]
run() {
	local name="$1" want="$2" calls="$3" state="$4" prs="$5"; shift 5
	setup "$state"; printf '%s' "$prs" > "$tmp/prs.json"; : > "$tmp/calls"
	( cd "$tmp/w" && env PATH="$tmp/bin:$PATH" PRS="$tmp/prs.json" CALLS="$tmp/calls" "$@" \
	  BRANCH="$branch" VERSION=26.12.1 SHA="$sha" CASK=xenia-files SOURCE=Krateos-BV/files-desktop \
	  GITHUB_REPOSITORY=Krateos-BV/homebrew-xenia-talk "$here/open-bump-pr.sh" ) >"$tmp/log" 2>&1
	local rc=$? got=ok; [ $rc -eq 0 ] || got=fail
	local did; did=$(paste -sd, "$tmp/calls")
	if [ "$got" = "$want" ] && [ "$did" = "$calls" ]; then echo "PASS $name"; pass=$((pass+1))
	else echo "FAIL $name (rc=$rc calls='$did')"; sed 's/^/    /' "$tmp/log"; failn=$((failn+1)); fi
}

open='[{"state":"open","html_url":"https://example/pull/1"}]'
closed='[{"state":"closed","html_url":"https://example/pull/1"}]'

run "no branch: push and open the PR"            ok   create,dispatch none  '[]'
if grep -qF "$sha" <<<"$(git -C "$tmp/remote" show "$branch:Casks/xenia-files.rb")"; then echo "PASS branch pushed with the bumped cask"; pass=$((pass+1)); else echo "FAIL branch not pushed"; failn=$((failn+1)); fi
run "PR creation refused fails the run"          fail ""              none  '[]' CREATE_FAILS=yes
run "branch without PR, still refused: fails"    fail ""              good  '[]' CREATE_FAILS=yes
run "branch without PR, allowed again: opens it" ok   create,dispatch good  '[]'
run "branch with open PR is a no-op"             ok   ""              good  "$open"
run "closed PR is not reopened"                  ok   ""              good  "$closed"
run "branch deleted after a closed PR: new PR"   ok   create,dispatch none  "$closed"
run "stale branch content fails the run"         fail ""              stale '[]'
run "PR listing error fails the run"             fail ""              good  '[]' LIST_FAILS=yes

echo "$pass passed, $failn failed"; [ "$failn" -eq 0 ]
