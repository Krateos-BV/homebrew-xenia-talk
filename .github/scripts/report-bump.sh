#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# XEN-690: a bump that did not merge. Retry the check once (GitHub sometimes gives
# a job no Mac runner), then open an issue assigned to a person, who gets an email.
#
# Environment: BRANCH, ATTEMPT (1 or 2), RUN_URL, ASSIGNEE, GITHUB_REPOSITORY, GH_TOKEN.

set -euo pipefail

: "${BRANCH:?}" "${ATTEMPT:?}" "${RUN_URL:?}" "${ASSIGNEE:?}" "${GITHUB_REPOSITORY:?}"

if [ "${ATTEMPT}" = 1 ]; then
	echo "First attempt failed; starting cask-check once more."
	gh api -X POST "repos/${GITHUB_REPOSITORY}/actions/workflows/cask-check.yml/dispatches" \
		-f ref="${BRANCH}" -f 'inputs[attempt]=2' && exit 0
	echo "::warning::Could not start the retry; raising the issue instead."
fi

title="Cask bump did not merge: ${BRANCH#bump/}"
body="@${ASSIGNEE} the automatic bump on \`${BRANCH}\` did not merge. The cask is still on the old version.

Run: ${RUN_URL}"

number="$(gh api "repos/${GITHUB_REPOSITORY}/issues?state=open&per_page=100" \
	| jq -r --arg t "${title}" '[.[] | select(.title == $t and (.pull_request | not))][0].number // ""')"
if [ -n "${number}" ]; then
	gh api "repos/${GITHUB_REPOSITORY}/issues/${number}/comments" -f body="Failed again: ${RUN_URL}" --jq .html_url
else
	gh api "repos/${GITHUB_REPOSITORY}/issues" -f title="${title}" -f body="${body}" -f "assignees[]=${ASSIGNEE}" --jq .html_url
fi
