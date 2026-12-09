---
title: CI tooling
weight: 50
group: tools
stack: GitHub Actions · Go
license: MIT
aliases: [/projects/ci/]
tagline: Shared CI for Go repositories, with caches that hold up on ephemeral runners.
summary: The CI my Go repositories share, in two repositories. go-ci-actions wraps the official setup-go and cache actions so builds and test results carry over between ephemeral runners, with companion actions that limit a run to what changed. ci holds release and documentation checks. Part consolidation, part performance work around current limits in GitHub's own actions.
repo: https://github.com/ashtonian/go-ci-actions
---

## What it solves

Every repository was growing its own copy of the same CI: Go setup, caching, change detection, release checks. These two repositories hold one pinned copy that the rest consume.

Some of it works around limits in the standard actions and may be retired as they improve. On ephemeral runners every job starts cold, and caching Go's directories has two catches. Repositories outgrow GitHub's 10 GiB cache and evict their own entries. And `go test` keys a cached result on the modification times of the files a test opens, which every checkout rewrites, so a package whose tests read `testdata` never replays a result recorded in another job. [go-ci-actions](https://github.com/ashtonian/go-ci-actions) keys caches on what determines their contents, prunes what a job didn't use before saving, and gives tracked files modification times derived from their contents.

[ci](https://github.com/ashtonian/ci) catches three failures no compiler sees: documentation that names a renamed function or links a moved section, a module that builds in its own workspace but not for someone fetching it from the proxy, and conflict markers left by a hand-resolved merge.

## Use it

After checkout, pinned to a reviewed commit:

```yaml
jobs:
  test:
    strategy:
      matrix:
        os: [ubuntu-latest, macos-latest]
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@<sha>
        with: {persist-credentials: false}
      - uses: ashtonian/go-ci-actions@FULL_COMMIT_SHA
        with:
          go-version-file: go.work          # default: go.mod
          workload: ${{ toJSON(matrix) }}   # one cache per matrix variant
      - run: go test ./...
```

On self-hosted runners that provide them, it also uses a shared remote build cache and a module proxy. Companion actions pick the jobs and Go packages a change affects (`scope`) and let the push that merges a pull request skip checks the pull request already passed on the same tree (`acceptance`).

The checks in ci run at a pinned version with nothing to install:

```bash
# Markdown against the code it documents: identifiers, links and anchors, code maps.
go run github.com/ashtonian/ci/doccheck@v0.1.0 -root . -allow .doccheck.json

# Build every module through a file-based proxy, at the version release-please will publish.
go run github.com/ashtonian/ci/modarchive@v0.1.0 -out "$tmp/proxy" \
  -manifest "$repo_root/.release-please-manifest.json" \
  "$repo_root/lib" "$repo_root/lib/plugin"

# Fail on any conflict marker left in a tracked file.
go run github.com/ashtonian/ci/gitx/cmd/conflictmarkers@v0.2.0 -root .
```

## Good at

- `go test` result reuse across checkouts and runners, which plain caching never gets, with cache keys that change only when their contents would.
- Staying under the cache limit: build objects unused since setup are pruned before each save.
- Running only what a change needs, and not rerunning on merge what the pull request already passed.
- Keeping docs honest: a renamed API, a moved section or a stale code-map row fails the build.
- Release checks that see what a consumer sees, archived with the Go toolchain's own module-zip rules.

## Not for

- Tools that judge freshness by modification time. Content-derived times are years in the past, so make, `tsc --build` or Cargo comparing tracked inputs with outputs restored from a cache can skip a rebuild; turn the feature off on those jobs.
- Changes Go cannot see, such as cgo system libraries. Integration and benchmark jobs should keep `-count=1`.
- A stable interface. Both are built for my repositories first, and pre-1.0.
