# ashtonkinslow.com

Source for [www.ashtonkinslow.com](https://www.ashtonkinslow.com): a short profile page, a projects section (a brief per library and tool: what it solves, how to use it, where it fits) and a list of merged open-source contributions. Built with [Hugo](https://gohugo.io), no theme and two small inline scripts (the dark-theme toggle and the open-source page's sort), deployed to GitHub Pages by GitHub Actions.

## Build, run, test

Requires Hugo 0.169.0 or later (templates use `.RawSummary`; `module.hugoVersion.min` warns on older versions); CI pins 0.172.0. Nothing else: no Node, no theme module.

| Command | What it does |
|---|---|
| `make serve` | Live-reloading server at http://localhost:1313 |
| `make build` | Production build into `public/` |
| `make preview` | Build for hosts with no directory index into `public-artifact/` (relative `.html` links, embedded fonts) |
| `make upstream` | Refresh contributions and figure dates locally with authenticated `gh` and `jq` |
| `./scripts/refresh-upstream.sh --reviewed-only` | Preview the scheduled refresh for previously reviewed projects |
| `./scripts/test-upstream.sh` | Check project filtering, date updates, incomplete results and repeat runs without contacting GitHub |
| `make clean` | Remove build output |

Pull requests run the refresh tests, Hugo build and internal link check on a GitHub-hosted runner. Pushes to `master` build and deploy. Both paths use the same build steps in `.github/actions/build-site` so they use the same Hugo version.

## Configuration

All in `config/_default/hugo.toml`.

| Key | Type | Default | Description |
|---|---|---|---|
| `baseURL` | URL | `https://www.ashtonkinslow.com/` | Canonical origin |
| `locale` | string | `en-US` | Document language |
| `params.description` | string | positioning line | Meta description and JSON-LD |
| `params.location` | string | `Austin, Texas` | Shown under the home page lede |
| `params.email` | string | `hello@ashtonkinslow.com` | Footer contact |
| `params.github` | URL | GitHub profile | Footer link and JSON-LD `sameAs` |
| `params.linkedin` | URL | LinkedIn profile | Footer link and JSON-LD `sameAs` |
| `params.figuresAsOf` | date | `2026-12-20` | Date printed beside every figure; update it when the figures change or `data/upstream.json` is regenerated |
| `params.fonts` | list | Plex Sans, Plex Mono 400/500 | Font files; `preload` marks the one preloaded |
| `params.matomo.trackerHost` | host | `t.m.ashtonkinslow.com` | The self-hosted Matomo tracker the analytics script loads from and reports to; remove `params.matomo` to build without analytics |
| `params.matomo.siteId` | integer | `1` | This site's ID in Matomo |
| `params.matomo.domain` | domain | `ashtonkinslow.com` | Links between its hosts count as internal; the visitor cookie is set for it and its subdomains |
| `menus.main` | list | Experience, Projects, Open source | Header links, in `weight` order; each `pageRef` must name a page |

`config/artifact/hugo.toml` overrides only what the preview build needs.

## Content and data

| Path | Holds |
|---|---|
| `content/_index.md` | Home lede, `principles` (each with `evidence`: a page ref or a name and URL; an unknown page ref fails the build), `featured` (the projects named in the home page's open-source line, each a `repo` and display `name`; one with no shown merged PRs fails the build) and the `also` list |
| `content/projects/_index.md` | Projects index: `summary` (the meta and Open Graph description only; the page shows no lead) and `groups` (each a `key` and a `title`), which set the display order on the index, the home page and every pager. `aliases` keeps the old `/work/` address working, and sends the retired `dotfiles`, `gitstead`, `go-ci-actions` and `ci` project pages here |
| `content/projects/*.md` | One page per project. Front matter: `group` (one of the index's keys; any other fails the build), `weight` (order within the group), `tagline` (the one-line summary in lists), `summary` (the lead), `repo` (required), `stack` and `license` (the line under the lead; leave `license` out when the repository has none), `selected: true` (listed under the home page's Selected projects; the rest appear under Also built), `facts` (the figures on the project's page), `aliases` (old addresses). Body sections, in order: What it solves, Use it, Good at, Not for, then any longer write-up. A fact (a `facts` entry) has a `label` and either a literal `value` or `upstream: merged` / `upstream: open` with `repos`, which counts that state's shown PRs in those repositories from `data/upstream.json` |
| `content/experience.md` | Page rendered by `layouts/experience.html`, first in the header. Its `summary` is the meta and Open Graph description only; the page shows no lead. `periods`, newest first, each a `years` span, the `company`, a `heading`, a one-line `summary`, a short `detail` paragraph and an `areas` list. Kept abstract: no titles, clients, figures or specific results, which the résumé carries. The home page's Experience outline shows each period's years, heading and summary from the same list. A missing field fails the build (`layouts/_partials/experience-periods.html`) |
| `content/open-source.md` | Page rendered by `layouts/open-source.html`: its `note` (a short paragraph under the count, left out when unset), then every shown project with its merged PRs, newest first, sortable by stars (the default and the order without JavaScript), most recent merge, PR count or name. The sort options and their directions are in the template; `assets/js/sort.js` only applies them, and keeps a non-default choice in `?sort=` so a sorted view can be linked |
| `data/upstream.json` | Public pull requests in repositories outside this account and its organisations, merged (`prs`) and open (`open`), from `make upstream` |
| `data/upstream_exclude.yaml` | Pull requests hidden from the site, each with a reason: list entries, typo fixes, docs- or example-only edits, housekeeping, dependency upgrades |

`layouts/_partials/upstream-projects.html` is the only place exclusions are applied. The open-source page, the home page summary, the totals, the project facts (`layouts/_partials/fact-value.html`) and the `{{</* upstream repo="owner/name" */>}}` shortcode all read from it, so they cannot disagree. An unknown repo in the shortcode or a figure fails the build.

### Refresh contributions

[Refresh open-source contributions](https://github.com/ashtonian/ashtonian.github.io/actions/workflows/upstream.yml) runs daily at 03:17 in `America/Chicago`. Use **Run workflow** on `master` to run it on demand. It checks merged and open PRs in the projects already listed in `data/upstream.json`. A first merge in another project needs a local review because the runner cannot see private organisation memberships or `.upstream-exclude`.

When contributions change, the workflow runs the refresh tests, Hugo build and link check on the proposed snapshot. It opens or updates one signed PR from `automation/upstream-refresh`, merges it and starts Pages on `master`. A run with only star, description or date changes does nothing. An interrupted run can pick up the open PR on the next refresh.

The workflow accepts only a single verified GitHub Actions commit from this repository whose parent is the tested `master` commit and whose entire tree matches the checked snapshot. It pins the merge request to that commit. The bot adds `[skip ci]` to the generated commit to avoid a duplicate PR run that would wait for human approval. Its PR links to the completed checks in the nightly run. The Pages dispatch runs independently. To hide a housekeeping change in an existing project, add its URL and reason to `data/upstream_exclude.yaml`.

To review new projects locally:

1. `make upstream`. Repositories owned by the account, or by any organisation it belongs to, are skipped without being named; `gh` needs the `read:org` scope to see private memberships.
2. If a project appears that is not in `data/upstream.json` yet, the run stops with exit 3 and lists it, writing nothing. Check each one. A repository to leave out entirely goes in `.upstream-exclude` (one `owner/name` per line), which is gitignored so its name is never published. Then run `UPSTREAM_ACCEPT_NEW=1 make upstream`.
3. Review the diff and add any PR that is housekeeping to `data/upstream_exclude.yaml`.
4. Check the diff and run `make build`. The refresh copies the snapshot date to `params.figuresAsOf` and this README. Commit all three files together when they change.

The generator accepts `UPSTREAM_AUTHOR` (GitHub login, default `ashtonian`) and `UPSTREAM_ACCEPT_NEW` (default `0`, set to `1` after local review). The nightly path always restricts the result to reviewed projects. GitHub Search returns at most 1,000 results per query. The script stops if the pages are incomplete or their counts disagree.

## Deployment

GitHub Pages with the source set to **GitHub Actions**. The custom domain `www.ashtonkinslow.com` is set in the repository's Pages settings; DNS and TLS sit in Cloudflare in front of Pages.

The workflow downloads the pinned Hugo release, verifies it against the release checksums, builds, checks internal links, and deploys with `actions/deploy-pages`. Actions are pinned by commit SHA; Dependabot proposes updates weekly.

## Operations

| Symptom | Check | Fix |
|---|---|---|
| A push did not change the live site | Actions tab: did `Site` run and pass on `master`? | A failed build never deploys; the previous version stays live. Fix the error in the log and push again. |
| The deploy passed but a browser still shows the old page | `curl -sI https://www.ashtonkinslow.com/`: `last-modified` is the deploy time when the edge has the new build; `cache-control: max-age` is how long browsers keep a page, set by Cloudflare's Browser Cache TTL (Caching → Configuration), not by Pages | Hard-reload (Cmd+Shift+R) or use a private window. To shorten the wait for everyone, set Browser Cache TTL to respect existing headers (Pages sends 10 minutes) |
| `https://ashtonkinslow.com/` redirects to `http://www…` | `curl -sI https://ashtonkinslow.com/`: the `location` header | Pages answers the apex over HTTP behind Cloudflare. Add a Cloudflare redirect rule from `ashtonkinslow.com/*` to `https://www.ashtonkinslow.com/${1}` (301) |
| Build fails on "broken: /path" | The link-check step names the href | Fix the link, or the page it should point at |
| Build fails in the `upstream` shortcode, a project fact or `home featured` | The error names the repo | The repo has no shown merged PRs in `data/upstream.json`: fix the repo name, regenerate, or check it isn't excluded in `data/upstream_exclude.yaml` |
| `make upstream` exits 3 | It lists the projects that are new since the last run | Check each; put any that must stay private in `.upstream-exclude`; rerun with `UPSTREAM_ACCEPT_NEW=1` |
| `make upstream` exits 1 | `gh auth status` | Log in with `gh auth login`, with the `read:org` scope |
| Scheduled refresh reports missing merges or an incomplete search | Check whether GitHub returned every page and whether any repository moved or changed visibility | Retry a partial search. Review renamed or removed projects locally before changing the approved snapshot |
| The nightly job stops while comparing the open PR | Check the latest commit on `automation/upstream-refresh` | Preserve any manual edits before replacing the bot branch. The comparison expects a verified GitHub Actions commit |
| The merge job stops | Compare the PR author, branch, signature, tree and base with the refresh run | If `master` advanced, rerun the refresh on `master`. Inspect unexpected edits before retrying |
| A nightly update merged but the site did not change | Check the publish job and the subsequent Site run | Run Site on `master` if the dispatch failed. The built-in token’s merge does not trigger a push workflow |
| Site serves GitHub's 404 for every page | Settings → Pages: source must be "GitHub Actions" and the custom domain `www.ashtonkinslow.com` | Restore both, then re-run the workflow |
| Console shows `ERR_NAME_NOT_RESOLVED` for `static.cloudflareinsights.com` | DNS for that host on the visitor's network | A DNS or ad blocker refusing Cloudflare's analytics beacon; the page is unaffected |
| Matomo records no visits | Devtools, Network tab, on the live site: `js/c.js` and `c` from the tracker host | `c.js` failing: the tracker host is down or does not resolve (check it in a browser). `c` answering 400: `params.matomo.siteId` names no site. `c` answering 204 proves only that the hit arrived, since Matomo answers 204 to the hits it drops too: check that the page's origin is one of site 1's URLs in home-ops' Matomo settings. A visitor's blocker refusing either request is expected; the page is unaffected |
| Fonts fall back to system fonts | Browser devtools, Network tab | The fingerprinted font files are missing from the build; rebuild |
| Theme toggle or the open-source sort missing | Is JavaScript blocked? Does `<html>` carry the `js` class (devtools, Elements)? | Controls marked `.js-only` show only once `head-init.html` adds `js`; restore its script in `head.html` and `head-fragment.html`, and fix any error the console logs |
| Sort control shows but clicking does nothing | Devtools console on `/open-source/` | `assets/js/sort.js` stops silently if it can't find `#contributions`, the `.sort` group or `#sort-status`; restore the ids in `layouts/open-source.html` |
| A dark-theme page flashes light on load | View source: `head-init.html`'s script must come before the `<style>` block in `<head>` | Restore its place in `head.html` and `head-fragment.html` |
| A page missing from Google | Search Console, URL Inspection; `curl -s https://www.ashtonkinslow.com/robots.txt` names the sitemap | Fix what the inspection reports; request indexing there |
| Build fails with `can't evaluate field RawSummary`, after a warning `not compatible with this Hugo version: Min 0.169.0` | `hugo version` | Install 0.169.0 or later; CI pins the version in `pages.yml` |

## Security and privacy

Fonts are self-hosted and the stylesheet is inlined. Production builds load self-hosted Matomo from `t.m.ashtonkinslow.com` (`layouts/_partials/analytics.html`; `hugo server` and the preview build do not): an async script and a beacon to the same host. It sets first-party cookies on `ashtonkinslow.com` and its subdomains (`_pk_id` for 13 months, `_pk_ses` for 30 minutes, `_pk_ref` for 6 months), keeps visitors' full IP addresses, and does not honour Do Not Track; it records page views, time on page, outlinks, downloads, uncaught JavaScript errors, page-load timings, and the browser's screen resolution and client hints (brand and full version, platform and its version, device model). There is no consent banner and no opt-out control. Cloudflare, in front of Pages, adds two things at its edge that are not in this repository: its Web Analytics beacon (a `static.cloudflareinsights.com` script, cookieless) in HTML served to browsers, and a `/cdn-cgi/speculation` prefetch rule. Both are zone settings in the Cloudflare dashboard (Web Analytics and Speed), and `curl` without browser headers does not see the beacon. The scripts are inline: the theme toggle on every page, which stores one `localStorage` key, `theme`, set only when a visitor clicks it, and the open-source sort, which stores nothing and keeps its choice in the URL. Without JavaScript the site renders light, in its default order, and neither control is shown. The only data the site publishes is already public on GitHub. The local refresh filters private memberships and the gitignored `.upstream-exclude` before listing new projects for review. The nightly job discards unreviewed project names before logging or exporting data. It refuses to drop previously recorded merges.

Keep the repository's Actions defaults at read-only, require approval for every outside contributor's fork workflows, and require full commit SHAs. Allow GitHub-owned actions and `peter-evans/create-pull-request`. Enable Actions to create PRs. The workflows use the built-in token and store no personal access token or signing key.

The `pull_request` workflow has read-only contents access, no persisted checkout credentials and no publishing steps. The nightly job builds on `master` with read access. The PR job has contents and pull request write permissions and takes three files from the same run's one-day artifact. The merge job has contents write and pull request read access. It runs the script from `master`. A separate job with Actions write access dispatches Pages after a successful merge. Only the Pages deploy job requests Pages and identity token write access. Keep the `github-pages` environment restricted to the `master` branch.

## Design

One column: a 52rem frame (`--measure`) for code, tables and lists, with running text held to a 40rem reading measure (`--measure-text`) inside it. The root size is 16px up to 1200px wide and grows to 18px at 1600px, so the column keeps its share of a laptop screen. IBM Plex Sans for text and IBM Plex Mono for figures, labels and identifiers (latin subsets from Fontsource, SIL Open Font License 1.1, `assets/fonts/OFL.txt`). Colours and spacing are tokens at the top of `assets/css/site.css`. Light is the default whatever the system setting; the header toggle switches to a dark theme built on Dracula's background, text and purple (secondary text is lighter than Dracula's comment colour to keep 4.5:1 contrast), and the choice persists per browser. Code blocks are highlighted at build time by Hugo's Chroma, which emits token classes; `site.css` colours them from `--code-*` tokens: Dracula's token colours in dark, the same roles darkened in light, every colour at 4.5:1 or better against the code background. `head-init.html` applies a saved choice in `<head>` before first paint, so a dark page never flashes light. GitHub, LinkedIn and the toggle use [Bootstrap Icons](https://icons.getbootstrap.com) 1.13.2 (MIT), inlined as SVG partials under `layouts/_partials/icons/`. Vertical rhythm: sections 3.5rem apart, 2.5rem above a heading, 1rem between blocks, and a heading or label closer to its own content than to anything else.

## Accessibility and search

- **Keyboard.** A skip link is the first tab stop. Everything focusable shares one focus ring (`:focus-visible`, 2px accent). The open-source sort is a radio group: Tab reaches the chosen option, the arrow keys change the sort, and a status region announces the new order. Code blocks and tables that scroll sideways take focus, so the arrow keys scroll them; each table is a region named by its column headings.
- **No dead controls, no layout shift.** `head-init.html` adds a `js` class to `<html>` before first paint. Controls that need JavaScript carry `.js-only` and are hidden only when that class is missing, so they never appear late and push the page down.
- **Motion.** Re-sorting slides each row to its place with a view transition; with `prefers-reduced-motion: reduce`, or in a browser without view transitions, the list redraws at once.
- **Project rows** (Projects and the home page). The name's link covers the row and opens the project's page on this site, marked "Overview and examples →"; the repository has its own "GitHub ↗" link above that layer, named "GitHub repository for <project>" for screen readers. Tab reaches the two in turn.
- **Headings.** One `h1` per page; each project on the open-source page is an `h2`, so a screen reader can jump between them.
- **Search.** Every page has a canonical URL and a description. `robots.txt` (`layouts/robots.txt`) allows everything and names the sitemap Hugo generates. The home page carries `WebSite` and `Person` structured data, which give Google the site's name; every other page carries a `BreadcrumbList`. The sitemap has no `lastmod`: several pages change when `data/upstream.json` does, which a file's Git date would not show, and Google trusts no `lastmod` from a site where some are wrong.
- **Checks.** Lighthouse (`npx lighthouse <url>`, and again with `--preset=desktop`) should score 100 in every category on the home, projects, open-source and a project page; anything less names the audit to fix. PageSpeed Insights runs the same audits against the live site, through Cloudflare.

## Code map

```
.github/workflows/pages.yml   build, link check, deploy
.github/dependabot.yml        weekly action updates
config/_default/hugo.toml     site config
config/artifact/hugo.toml     preview-build overrides
content/                      home, experience, projects/, open-source
data/                         upstream.json (generated), upstream_exclude.yaml (curated)
scripts/update-upstream.sh    searches GitHub and filters repositories
scripts/refresh-upstream.sh   compares snapshots and updates figure dates
scripts/merge-upstream.sh     verifies and merges the tested bot commit
scripts/test-upstream.sh      offline refresh and merge checks
.github/actions/build-site/   shared Hugo build and internal link check
.github/workflows/            pull-request.yml checks PRs, upstream.yml refreshes and merges, pages.yml deploys master
layouts/baseof.html           document shell (fragment mode for the preview build's root page)
layouts/home.html             home
layouts/projects/list.html    projects index, grouped
layouts/projects/page.html    project page and its pager
layouts/open-source.html      contributions
layouts/experience.html       experience periods
layouts/404.html              not found
layouts/_partials/            head, header, footer, styles, lists, totals, project facts
layouts/_partials/projects-ordered.html   the one display order of project pages; checks each page's group
layouts/_partials/experience-periods.html   the experience periods for that page and the home outline; checks each period's fields
layouts/_partials/head-init.html   in <head>, before paint: the js class and a saved dark theme
layouts/_partials/analytics.html   Matomo tracking, production builds only
layouts/_partials/theme-*.html   theme: toggle (header button), script (wiring)
layouts/_partials/icons/      Bootstrap Icons as inline SVG
layouts/_shortcodes/upstream.html
layouts/_markup/render-table.html   tables scroll inside their own box on phones, keyboard-focusable
layouts/robots.txt            allows everything, names the sitemap
assets/css/                   site.css (tokens, layout), fonts.css (template)
assets/js/sort.js             the open-source page's sort, inlined by its template
assets/fonts/                 Plex woff2 files and licence
static/                       favicon
```
