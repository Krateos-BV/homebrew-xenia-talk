#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Self-test for bump-cask.sh (XEN-480). No network.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; failn=0
sha() { printf '%064x' "$1"; }

run() { # run <name> <ok|fail> <expect-bumped|-> <current> <tag> <asset-digest> <sums-hash> [draft] [asset-present]
	local name="$1" want="$2" bumped="$3" cur="$4" tag="$5" dig="$6" sumh="$7" pre="${8:-false}" present="${9:-yes}"
	rm -rf "$tmp/w"; mkdir -p "$tmp/w/Casks"
	cat > "$tmp/w/Casks/xenia-files.rb" <<CASK
cask "xenia-files" do
  version "${cur}"
  sha256 "$(sha 1)"

  url "https://example/v#{version}/Xenia-Files-v#{version}-macos-arm64-signed.dmg"
end
CASK
	local an="Xenia-Files-${tag}-macos-arm64-signed.dmg"; [ "$present" = yes ] || an="other.dmg"
	jq -n --arg t "$tag" --arg a "$an" --arg d "$dig" --argjson p "$pre" \
	  '{tag_name:$t,draft:false,prerelease:$p,assets:[{name:$a,digest:$d}]}' > "$tmp/rel.json"
	printf '%s  %s\n' "$sumh" "Xenia-Files-${tag}-macos-arm64-signed.dmg" > "$tmp/sums"
	: > "$tmp/out"
	( cd "$tmp/w" && git init -q . && git add . && git -c user.name=t -c user.email=t@t commit -qm i \
	  && RELEASE_JSON="$tmp/rel.json" SUMS_FILE="$tmp/sums" GITHUB_OUTPUT="$tmp/out" \
	     "$root/.github/scripts/bump-cask.sh" xenia-files Krateos-BV/files-desktop 'Xenia-Files-v{version}-macos-arm64-signed.dmg' ) >"$tmp/log" 2>&1
	local rc=$?; local got=ok; [ $rc -eq 0 ] || got=fail
	local b; b=$(sed -n 's/^bumped=//p' "$tmp/out")
	if [ "$got" = "$want" ] && { [ "$bumped" = "-" ] || [ "$b" = "$bumped" ]; }; then echo "PASS $name"; pass=$((pass+1))
	else echo "FAIL $name (rc=$rc bumped='$b')"; sed 's/^/    /' "$tmp/log"; failn=$((failn+1)); fi
}

new=$(sha 7)
run "newer release bumps"               ok   true  26.11.19 v26.12.1  "sha256:$new" "$new"
if grep -q "version \"26.12.1\"" "$tmp/w/Casks/xenia-files.rb" && grep -q "sha256 \"$new\"" "$tmp/w/Casks/xenia-files.rb" \
   && [ "$(cd "$tmp/w" && git diff --numstat | awk '{print $1+$2}')" = "4" ]; then echo "PASS cask rewritten, two lines only"; pass=$((pass+1)); else echo "FAIL cask rewrite"; failn=$((failn+1)); fi
run "same version is a no-op"           ok   false 26.12.1  v26.12.1  "sha256:$new" "$new"
run "older release never downgrades"    ok   false 26.12.1  v26.11.19 "sha256:$new" "$new"
run "4-part version beats 3-part"       ok   true  26.12.1  v26.12.1.1 "sha256:$new" "$new"
run "prerelease is skipped"             ok   false 26.11.19 v26.12.1  "sha256:$new" "$new" true
run "missing asset is skipped"          ok   false 26.11.19 v26.12.1  "sha256:$new" "$new" false no
run "digest vs SHA256SUMS mismatch"     fail -     26.11.19 v26.12.1  "sha256:$new" "$(sha 8)"
run "malformed digest"                  fail -     26.11.19 v26.12.1  "sha256:xyz" "$new"
run "empty digest is skipped"           ok   false 26.11.19 v26.12.1  "" "$new"
run "upstream-style tag is refused"     fail -     26.11.19 v34.0.3   "sha256:$new" "$new"

echo "$pass passed, $failn failed"; [ "$failn" -eq 0 ]
