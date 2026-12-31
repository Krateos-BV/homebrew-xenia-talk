#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# XEN-690: merge a cask bump PR once cask-check has passed on it. Exits non-zero
# whenever the PR should have merged and did not, so the caller can raise an alert.
#
# Environment: BRANCH (bump/<cask>-<version>), HEAD_SHA (the commit cask-check
# tested), CHANGES_RESULT, FILES_RESULT, TALK_RESULT (job results),
# GITHUB_REPOSITORY, GH_TOKEN.
#
# Merges only when all of these hold: the PR is open, by github-actions[bot], from
# this repository into main, still at HEAD_SHA; it changes nothing but the version
# and sha256 lines of the one cask; that cask's Mac job succeeded; and the version
# is still the source repo's latest release. That last one is the hold: marking a
# release as pre-release stops its bump, which then stays open without an alert.

set -euo pipefail

: "${BRANCH:?}" "${HEAD_SHA:?}" "${CHANGES_RESULT:?}" "${FILES_RESULT:?}" "${TALK_RESULT:?}" "${GITHUB_REPOSITORY:?}"
owner="${GITHUB_REPOSITORY%%/*}"

die() { echo "::error::$*"; exit 1; }
hold() { echo "::warning::Not merging: $*"; exit 0; }

[[ "${BRANCH}" =~ ^bump/(xenia-files|xenia-talk)-(2[6-9](\.[0-9]+){2,3})$ ]] || die "Not a bump branch: ${BRANCH}"
cask="${BASH_REMATCH[1]}"; version="${BASH_REMATCH[2]}"
case "${cask}" in
	xenia-files) source=Krateos-BV/files-desktop; own="${FILES_RESULT}"; other="${TALK_RESULT}" ;;
	xenia-talk) source=Krateos-BV/talk-desktop; own="${TALK_RESULT}"; other="${FILES_RESULT}" ;;
esac

[ "${CHANGES_RESULT}" = success ] || die "Selecting the casks to check: ${CHANGES_RESULT}"
[ "${own}" = success ] || die "${cask} check did not pass: ${own}"
[ "${other}" = success ] || [ "${other}" = skipped ] || die "The other cask's check: ${other}"

prs="$(gh api "repos/${GITHUB_REPOSITORY}/pulls?head=${owner}:${BRANCH}&base=main&state=all&per_page=100")"
pr="$(jq -c '[.[] | select(.state == "open")][0] // empty' <<<"${prs}")"
if [ -z "${pr}" ]; then
	[ "$(jq 'length' <<<"${prs}")" -gt 0 ] && hold "the PR for ${BRANCH} is already closed or merged"
	die "No PR for ${BRANCH}"
fi
number="$(jq -r '.number' <<<"${pr}")"
[ "$(jq -r '.user.login' <<<"${pr}")" = "github-actions[bot]" ] || die "PR ${number} was not opened by the bump workflow"
[ "$(jq -r '.head.repo.full_name' <<<"${pr}")" = "${GITHUB_REPOSITORY}" ] || die "PR ${number} comes from another repository"
[ "$(jq -r '.head.sha' <<<"${pr}")" = "${HEAD_SHA}" ] || die "PR ${number} moved since it was checked"

files="$(gh api "repos/${GITHUB_REPOSITORY}/pulls/${number}/files?per_page=100")"
[ "$(jq -r '[.[] | "\(.status) \(.filename)"] | join(",")' <<<"${files}")" = "modified Casks/${cask}.rb" ] \
	|| die "PR ${number} changes more than Casks/${cask}.rb"
changed="$(jq -r '.[0].patch // ""' <<<"${files}" | grep -E '^[+-]' || true)"
[ "$(grep -c . <<<"${changed}")" -eq 4 ] \
	&& [ "$(grep -cE '^[+-]  version "[0-9.]+"$' <<<"${changed}")" -eq 2 ] \
	&& [ "$(grep -cE '^[+-]  sha256 "[0-9a-f]{64}"$' <<<"${changed}")" -eq 2 ] \
	&& grep -qxF "+  version \"${version}\"" <<<"${changed}" \
	|| die "PR ${number} changes more than the version and sha256 lines"

latest="$(gh api "repos/${source}/releases/latest" --jq .tag_name)"
[ "${latest}" = "v${version}" ] || hold "${source}'s latest release is ${latest}, not v${version}"

gh api -X PUT "repos/${GITHUB_REPOSITORY}/pulls/${number}/merge" -f merge_method=merge -f sha="${HEAD_SHA}" --jq .sha \
	|| die "GitHub refused to merge PR ${number}"
echo "Merged PR ${number} (${cask} ${version})"
