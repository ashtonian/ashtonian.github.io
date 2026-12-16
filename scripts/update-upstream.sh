#!/usr/bin/env bash
# Regenerate data/upstream.json: public pull requests by $UPSTREAM_AUTHOR in
# repositories outside that account and outside every organisation it belongs to,
# grouped by repository. Each project carries its merged pull requests and, for the
# case studies' counts, the ones still open.
#
#   scripts/update-upstream.sh            # writes data/upstream.json
#   scripts/update-upstream.sh --reviewed-only  # restrict to projects already in the file
#   UPSTREAM_AUTHOR=someone scripts/update-upstream.sh out.json
#
# Work merged into the author's own organisations is not an outside contribution, so
# those organisations are skipped without being named anywhere. Other repositories to
# leave out entirely go in .upstream-exclude, one owner/name per line; that file is
# gitignored so the names stay private. Individual PRs are hidden from the site with
# data/upstream_exclude.yaml.
#
# A project that is not already in the output file stops the run, so nothing new is
# published unseen: check each one listed, add any that must stay private to
# .upstream-exclude, then rerun with UPSTREAM_ACCEPT_NEW=1.
#
# Requires gh (authenticated; read:org shows private memberships) and jq.
set -euo pipefail

reviewed_only=false
if [ "${1:-}" = --reviewed-only ]; then
  reviewed_only=true
  shift
fi
author=${UPSTREAM_AUTHOR:-ashtonian}
out=${1:-data/upstream.json}
exclude_file=.upstream-exclude

for tool in gh jq; do
  command -v "$tool" >/dev/null || { echo "update-upstream: $tool is required" >&2; exit 1; }
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The Actions token cannot see private memberships. Only a local refresh may
# discover projects, and the scheduled job filters before printing any names.
if "$reviewed_only"; then
  jq -e '[.projects[].repo] | select(length > 0)' "$out" > "$tmp/known.json"
  gh api "users/${author}/orgs" --paginate --jq '.[].login' > "$tmp/orgs"
else
  echo null > "$tmp/known.json"
  login=$(gh api user --jq .login)
  if [ "$(printf '%s' "$login" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$author" | tr '[:upper:]' '[:lower:]')" ]; then
    gh api user/orgs --paginate --jq '.[].login' > "$tmp/orgs"
  else
    echo "update-upstream: authenticated as $login, not $author; only $author's public organisation memberships are skipped" >&2
    gh api "users/${author}/orgs" --paginate --jq '.[].login' > "$tmp/orgs"
  fi
fi
{ printf '%s\n' "$author"; cat "$tmp/orgs"; } | tr '[:upper:]' '[:lower:]' | jq -R . | jq -s . > "$tmp/owners.json"

touch "$tmp/exclude"
[ -f "$exclude_file" ] && grep -v '^\s*\(#\|$\)' "$exclude_file" > "$tmp/exclude" || true
jq -R . "$tmp/exclude" | jq -s 'map(ascii_downcase)' > "$tmp/exclude.json"

# search_prs <state qualifier> <file>: one JSON object per PR, skipped owners and
# excluded repositories removed.
search_prs() {
  gh api -X GET search/issues \
    -f q="author:${author} type:pr is:public ${1} -user:${author}" \
    -f per_page=100 --paginate --slurp \
    | jq -c --slurpfile owners "$tmp/owners.json" --slurpfile exclude "$tmp/exclude.json" \
        --slurpfile known "$tmp/known.json" '
        if length == 0 or any(.[]; .incomplete_results != false) or
           ([.[].items[]] | length) != .[0].total_count
        then error("incomplete GitHub search, retry the refresh") else . end
        | .[].items[]
        | {repo: (.repository_url | sub("^https://api.github.com/repos/"; "")),
           title: (.title | gsub("^\\s+|\\s+$"; "")), url: .html_url,
           merged: .pull_request.merged_at[0:10], opened: .created_at[0:10]}
        | select($known[0] == null or (.repo | IN($known[0][])))
        | select((.repo | split("/")[0] | ascii_downcase | IN($owners[0][])) | not)
        | select((.repo | ascii_downcase | IN($exclude[0][])) | not)' \
    > "$2"
}
search_prs is:merged "$tmp/merged.jsonl"
search_prs is:open "$tmp/open.jsonl"

jq -r '.repo' "$tmp/merged.jsonl" | sort -u > "$tmp/repos"

if "$reviewed_only"; then
  # A restricted or partial search must never erase previously published merges.
  jq -e --slurpfile merged "$tmp/merged.jsonl" '
    ([.projects[].prs[].url] - [$merged[].url]) == []
  ' "$out" >/dev/null || { echo "update-upstream: missing prior merges, review locally" >&2; exit 1; }
elif [ -f "$out" ] && [ "${UPSTREAM_ACCEPT_NEW:-0}" != 1 ]; then
  jq -r '.projects[].repo' "$out" | sort -u > "$tmp/known"
  comm -23 "$tmp/repos" "$tmp/known" > "$tmp/new"
  if [ -s "$tmp/new" ]; then
    {
      echo "update-upstream: projects not in $out yet; check each is one you want listed:"
      sed 's/^/  /' "$tmp/new"
      echo "Add any that must stay private to $exclude_file, then rerun with UPSTREAM_ACCEPT_NEW=1."
    } >&2
    exit 3
  fi
fi

while IFS= read -r repo; do
  gh api "repos/${repo}" | jq -ce --arg repo "$repo" '
    if .private != false or .full_name != $repo then error("repository moved or is no longer public") else
      {repo: .full_name, url: .html_url, stars: .stargazers_count, description: (.description // "")}
    end'
done < "$tmp/repos" > "$tmp/repos.jsonl"

jq -n \
  --slurpfile merged "$tmp/merged.jsonl" \
  --slurpfile open "$tmp/open.jsonl" \
  --slurpfile repos "$tmp/repos.jsonl" \
  --arg generated "$(date -u +%F)" \
  --arg author "$author" \
  'def number: .url | split("/") | last | tonumber;
   {
     generated: $generated,
     source: "GitHub search: public pull requests by \($author) in repositories outside that account and its organisations",
     projects: (
       [ $repos[] as $r
         | $r + {
             prs: ([ $merged[] | select(.repo == $r.repo) | {title, url, merged} ] | sort_by(.merged, number) | reverse),
             open: ([ $open[] | select(.repo == $r.repo) | {title, url, opened} ] | sort_by(.opened, number) | reverse)
           } ]
       | sort_by(-.stars, (.repo | ascii_downcase))
     )
   }' > "$out"

echo "update-upstream: wrote $out ($(jq '.projects | length' "$out") projects, $(jq '[.projects[].prs[]] | length' "$out") merged and $(jq '[.projects[].open[]] | length' "$out") open pull requests)"
