#!/usr/bin/env bash
# Run only from the trusted master checkout, never from the proposed branch.
set -euo pipefail

[[ $PR_NUMBER =~ ^[1-9][0-9]*$ && $PR_HEAD =~ ^[0-9a-f]{40}$ && $CHECKED_TREE =~ ^[0-9a-f]{40}$ ]] ||
  { echo "Missing or invalid refresh outputs" >&2; exit 1; }
repo="repos/$GITHUB_REPOSITORY"
pr="$repo/pulls/$PR_NUMBER"

gh api "$pr" | jq -e '
  .state == "open" and .draft == false and .user.login == "github-actions[bot]" and
  .base.repo.full_name == env.GITHUB_REPOSITORY and .base.ref == "master" and
  .head.repo.full_name == env.GITHUB_REPOSITORY and .head.ref == env.REFRESH_BRANCH and
  .head.sha == env.PR_HEAD and .base.sha == env.GITHUB_SHA and .commits == 1
' >/dev/null || { echo "Expected a single bot update from the refresh branch" >&2; exit 1; }

# The tree covers every path, mode and byte, including the unchanged files.
gh api "$repo/commits/$PR_HEAD" | jq -e '
  .author.login == "github-actions[bot]" and .commit.verification.verified == true and
  [.parents[].sha] == [env.GITHUB_SHA] and .commit.tree.sha == env.CHECKED_TREE
' >/dev/null || { echo "The signed commit must match the tested tree" >&2; exit 1; }

[ "$(gh api "$repo/commits/master" --jq .sha)" = "$GITHUB_SHA" ] ||
  { echo "Master advanced, rerun the refresh" >&2; exit 1; }
gh api --method PUT "$pr/merge" -f sha="$PR_HEAD" -f merge_method=merge |
  jq -e 'select(.merged == true) | .sha'
