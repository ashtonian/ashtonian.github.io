---
title: dotfiles
weight: 70
group: tools
stack: Go engine · Zsh · macOS
license: GPL-3.0
tagline: A macOS setup as per-machine features that apply, converge and remove cleanly.
summary: My macOS configuration, installed by a small Go engine that applies features per machine, records what it put where, and removes exactly that when a feature is turned off.
repo: https://github.com/ashtonian/dotfiles
---

## What it solves

Most dotfiles repositories put every package and setting on every machine, and a script that symlinks directories cannot say what it changed or take it back. Here each piece is a feature: files, generated config, Homebrew packages, LaunchAgents and app settings. Profiles and a per-machine file choose which features a machine gets. A machine that pulls the repository reaches the state it describes without manual steps.

## Use it

On a fresh Mac, after `xcode-select --install`:

```sh
git clone https://github.com/ashtonian/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
less install.sh profiles/*.toml
~/.dotfiles/install.sh --profiles base,dev,desktop
```

Override one feature, setting or app setting for one machine in `~/.config/dotfiles/machine.toml`, then preview and apply:

```toml
profiles = ["base", "dev", "desktop", "server"]

[features]
disable = ["tool.colorls"]

[prefs]
"muxy:terminal.font_size" = 13.0
```

```sh
dotfiles check
dotfiles apply --dry-run
dotfiles apply
```

## Good at

- Changes that can be taken back. `apply` links files one by one, never whole directories, records each in a state file, and never overwrites a file it did not create.
- Settings tools rewrite. Those get managed copies, and app settings that share a file with a machine's own state are owned key by key.
- Keeping private facts out of a public repository. Client and private-host details live in per-context private overlays, and a check fails on any name from their deny lists.
- Staying in sync across machines. Every four hours it publishes edits as signed commits after a secret scan, and merges another machine's changes only once they plan cleanly on this one.

## Not for

- Use as is. It is my configuration; take the engine and the layout, not the profiles.
- Windows or Linux desktops. The installer targets macOS, and the old Windows scripts are kept for reference only.
