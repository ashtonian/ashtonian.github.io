---
title: gitstead
weight: 30
group: tools
stack: Go · macOS and Linux
license: MIT
tagline: Repo sync across forges and accounts, and isolated workspaces for coding agents.
summary: Find, clone and keep repositories in sync across GitHub, GitLab and Gitea or Forgejo, each with the right account's identity, and run several coding agents on a repository at once, each in a copy of its own, with their uncommitted work backed up.
repo: https://github.com/ashtonian/gitstead
---

## What it solves

Working across several forges, several accounts on each and several machines leaves clones scattered across the disk, the wrong commit identity in some of them, and uncommitted work nothing backs up. Running coding agents in parallel adds copies of each repository that nobody cleans up safely. gitstead keeps one layout of every repository a set of rules finds, writes each account's SSH key, identity and signing into the repositories it covers, and gives each agent its own branch and working copy.

## Use it

```bash
brew install --cask ashtonian/tap/gitstead        # macOS
go install github.com/ashtonian/gitstead@latest
docker pull ghcr.io/ashtonian/gitstead            # linux/amd64, linux/arm64
```

```bash
gitstead setup     # a few questions, a review, then it writes the config, clones and installs the background sync
gitstead status    # what it tracks
gitstead cd api    # jump to a repo
```

Preview a selection before anything is cloned, then clone it and keep the rule so later syncs pick up new matches:

```bash
gitstead clone --org acme --name billing --dry-run
gitstead clone --org acme --name billing
```

Four agents on one repository, each in its own worktree on its own branch, opened side by side:

```bash
gitstead ws create app --repo github.com/me/app --agents 4
gitstead ws open app --agent claude
gitstead top
```

## Good at

- Many accounts on many forges: GitHub and GitHub Enterprise, GitLab including self-hosted, and Gitea or Forgejo, discovered by owner, organization, group or search and filtered by name, language or topic.
- Not losing work. Backups of uncommitted changes never touch the working tree, index, branches or stash, and nothing is deleted until what only it holds is archived and verified.
- Parallel agents. Copies come from the tracked clone, so nothing downloads twice; each agent gets its own ports and environment, and a running agent's copy cannot be removed under it.
- Several machines from one configuration, with a section per machine and `plan` to preview a change before `apply`.

## Not for

- Windows or Bitbucket. It runs on macOS and Linux and speaks to GitHub, GitLab and Gitea or Forgejo.
- Doing your Git for you. It fetches and backs up, and fast-forwards a clean clone only when asked; it never merges, rebases, commits or pushes your branches.
- A server. There is no daemon; the host's scheduler runs `gitstead sync`.
