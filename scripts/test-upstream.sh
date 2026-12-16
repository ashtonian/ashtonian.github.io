#!/usr/bin/env bash
# Exercise the real generator with controlled API pages, including results we
# cannot safely or reliably produce on GitHub.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/scripts" "$tmp/data" "$tmp/config/_default"
cp scripts/{refresh,update,merge}-upstream.sh "$tmp/scripts/"
cd "$tmp"
export PATH="$tmp:$PATH"
export UPSTREAM_AUTHOR=example
unset UPSTREAM_ACCEPT_NEW

cat > gh <<'API'
#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  'api user --jq .login') echo example ;;
  'api user/orgs '*|'api users/example/orgs '*) echo member ;;
  *'search/issues '*'is:merged '*) cat merged.json ;;
  *'search/issues '*'is:open '*) echo '[{"total_count":0,"incomplete_results":false,"items":[]}]' ;;
  'api repos/public/project') cat repo.json ;;
  'api repos/example/site/pulls/7') cat pr.json ;;
  'api repos/example/site/commits/master --jq .sha') cat master ;;
  'api repos/example/site/commits/'*) cat commit.json ;;
  'api --method PUT repos/example/site/pulls/7/merge '*)
    printf '%s\n' "$*" > merge-request
    echo '{"merged":true,"sha":"merged"}' ;;
  *) echo "Unexpected request" >&2; exit 1 ;;
esac
API
chmod +x gh
echo '{"full_name":"public/project","html_url":"https://github.com/public/project","private":false,"stargazers_count":42}' >repo.json
echo '  figuresAsOf = "2000-01-01"' >config/_default/hugo.toml
echo '| params.figuresAsOf | date | 2000-01-01 |' >README.md
cat >data/upstream.json <<'JSON'
{"generated":"2000-01-01","projects":[{"repo":"public/project","stars":1,"prs":[
  {"title":"First","url":"https://github.com/public/project/pull/1","merged":"2000-01-01"}
],"open":[]}]}
JSON
jq -n '
  def pr($repo; $number; $title):
    {repository_url: ("https://api.github.com/repos/" + $repo),
     html_url: ("https://github.com/" + $repo + "/pull/" + ($number|tostring)), title: $title,
     pull_request: {merged_at: "2000-01-01T12:00:00Z"}};
  [{total_count: 4, incomplete_results: false,
    items: [pr("public/project";1;"First"), pr("unreviewed/project";2;"New")]},
   {total_count: 4, incomplete_results: false,
    items: [pr("member/project";3;"Internal"), pr("ignored/project";4;"Excluded")]}]
' >merged.json
echo ignored/project >.upstream-exclude
cp data/upstream.json original.json

# A newly discovered project needs local review, even when the owner is signed in.
status=0
./scripts/refresh-upstream.sh >local.log 2>&1 || status=$?
[ "$status" -eq 3 ]
grep -q 'unreviewed/project' local.log
if grep -Eq '(member|ignored)/project' local.log; then exit 1; fi
cmp original.json data/upstream.json

# Star and date changes alone must not open a PR. Unknown names stay out of CI logs.
./scripts/refresh-upstream.sh --reviewed-only >nightly.log 2>&1
if grep -Eq '(unreviewed|member|ignored)/project' nightly.log; then exit 1; fi
cmp original.json data/upstream.json

jq '.[0].items[0].title = "Updated"' merged.json >changed.json
cp changed.json merged.json
./scripts/refresh-upstream.sh --reviewed-only
jq -e '(.projects|length) == 1 and .projects[0].prs[0].title == "Updated"' data/upstream.json >/dev/null
date=$(jq -er .generated data/upstream.json)
grep -Fq "$date" config/_default/hugo.toml
grep -Fq "$date" README.md
cp data/upstream.json refreshed.json
./scripts/refresh-upstream.sh --reviewed-only
cmp refreshed.json data/upstream.json
cp original.json data/upstream.json

for invalid in '.[0].incomplete_results = true' '.[0].total_count = 5' '.[0].items[0].html_url += "0"'; do
  jq "$invalid" changed.json >merged.json
  if ./scripts/refresh-upstream.sh --reviewed-only; then exit 1; fi
  cmp original.json data/upstream.json
done

# Only the signed snapshot produced from this run's base may reach the merge API.
export GITHUB_REPOSITORY=example/site REFRESH_BRANCH=automation/upstream-refresh PR_NUMBER=7
export GITHUB_SHA=1111111111111111111111111111111111111111
export PR_HEAD=2222222222222222222222222222222222222222
export CHECKED_TREE=3333333333333333333333333333333333333333
echo "$GITHUB_SHA" >master
jq -n '{
  state:"open", draft:false, user:{login:"github-actions[bot]"}, commits:1,
  base:{repo:{full_name:env.GITHUB_REPOSITORY},ref:"master",sha:env.GITHUB_SHA},
  head:{repo:{full_name:env.GITHUB_REPOSITORY},ref:env.REFRESH_BRANCH,sha:env.PR_HEAD}
}' >bot.json
jq -n '{
  author:{login:"github-actions[bot]"},parents:[{sha:env.GITHUB_SHA}],
  commit:{verification:{verified:true},tree:{sha:env.CHECKED_TREE}}
}' >signed.json

expect_rejection() {
  if ./scripts/merge-upstream.sh >merge.log 2>&1; then
    echo "Unexpected merge for $1" >&2
    exit 1
  fi
  test ! -e merge-request
}

cp signed.json commit.json
for change in '.head.repo.full_name="other/site"' '.user.login="other"' '.draft=true' \
              '.head.sha="replaced"' '.base.ref="other"' '.head.ref="other"' '.commits=2'; do
  jq "$change" bot.json >pr.json
  expect_rejection "$change"
done
cp bot.json pr.json
for change in '.commit.verification.verified=false' '.author.login="other"' \
              '.commit.tree.sha="extra-files"' '.parents[0].sha="different-base"'; do
  jq "$change" signed.json >commit.json
  expect_rejection "$change"
done
cp signed.json commit.json
echo advanced >master
expect_rejection 'master advanced'
echo "$GITHUB_SHA" >master
./scripts/merge-upstream.sh
grep -Fxq "api --method PUT repos/example/site/pulls/7/merge -f sha=$PR_HEAD -f merge_method=merge" merge-request
