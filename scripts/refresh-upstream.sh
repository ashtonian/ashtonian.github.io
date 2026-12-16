#!/usr/bin/env bash
# Refresh the snapshot and the two copies of its date together.
set -euo pipefail

data=data/upstream.json
config=config/_default/hugo.toml
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Date, descriptions, star counts and star-based ordering can change every day.
contributions() {
  jq -S '[.projects[] | {repo, prs, open}] | sort_by(.repo)' "$1"
}

cp "$data" "$tmp/upstream.json"
case "${1:-}" in
  --reviewed-only)
    ./scripts/update-upstream.sh --reviewed-only "$tmp/upstream.json"
    contributions "$tmp/upstream.json" > "$tmp/new"
    for previous in "$data" "${2:-}"; do
      [ -n "$previous" ] || continue
      contributions "$previous" > "$tmp/previous"
      if cmp -s "$tmp/new" "$tmp/previous"; then
        echo "No new contribution changes."
        exit 0
      fi
    done
    ;;
  '') ./scripts/update-upstream.sh "$tmp/upstream.json" ;;
  *) echo "usage: $0 [--reviewed-only [pending-snapshot]]" >&2; exit 2 ;;
esac

date_re='[0-9]{4}-[0-9]{2}-[0-9]{2}'
generated=$(jq -er '.generated' "$tmp/upstream.json")
[[ $generated =~ ^${date_re}$ ]] || { echo "Invalid snapshot date" >&2; exit 1; }
for file in "$config" README.md; do
  if [ "$(grep -Ec "figuresAsOf.*$date_re" "$file")" != 1 ]; then
    echo "Expected one figuresAsOf date in $file" >&2
    exit 1
  fi
  sed -E "/figuresAsOf/s/$date_re/$generated/" "$file" > "$tmp/${file##*/}"
done
cp "$tmp/hugo.toml" "$config"
cp "$tmp/README.md" README.md
cp "$tmp/upstream.json" "$data"
