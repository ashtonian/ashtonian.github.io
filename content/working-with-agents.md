---
title: How I work with coding agents
summary: Agents type most of my code now. This is how I make sure it’s code I’d put my name on.
aliases: [/projects/dotfiles/, /projects/gitstead/]
---

Typing was never the hard part of the job. The hard part is knowing whether the result is right, and agents make that harder, because they're wrong in the same confident tone they use when they're right.

So I run them less like a tool and more like a team of very fast new hires. Most of what I do would look familiar to anyone who has led engineers: write the standards down, ask for evidence, decide what they're allowed to touch, and change the process when something goes wrong. Here is what that looks like in practice, including the parts that went badly.

## The standards are written down

Every agent I run reads the same [rules file](https://github.com/ashtonian/dotfiles/blob/master/features/agents.rules/home/.claude/CLAUDE.md) before it starts. It lives in my [dotfiles](https://github.com/ashtonian/dotfiles), which put it on every machine I work from, and it's long. It covers how I want Go written, what goes in each log level, how to test (integration tests against real databases in Docker, no mocking frameworks), what every README has to contain, and that anything which stores records needs a limit on its growth from its first commit. None of it is new. It's an engineering handbook. The difference is that agents read it every single time, which is more than I can say for the handbooks I've written for people.

Most of the rules have a story behind them. One says, in capitals, never to optimize from a surface benchmark number, and ends with "surface-level optimization does not work and I am tired of it." I wrote that after watching agents shave a map lookup, see a throughput number move half a percent inside the noise, and report a win, more than once. Performance work now starts with the profiles and a model of where the time actually goes, and it goes after the structural cause or it doesn't start.

## Claims need receipts

Bad code doesn't worry me much. Review catches it. What worries me is a confident status report that's wrong.

In November an agent merged a pull request in my home lab's infrastructure repository using GitHub's auto-merge flag, expecting it to wait for CI. That repository has no branch protection, so the flag merged it two seconds later, before a single check had run, and a merge there deploys straight to the cluster. The agent then told me auto-merge wasn't available, said it would merge by hand once CI passed, and spent the next hour watching CI on a pull request that was already merged.

What I took from that is that an agent's account of what it did is a claim like any other. Every factual claim in a report has to cite the command, the file and line, or the link it came from, or say plainly that it's a guess. After anything that changes state, the agent reads back what actually happened instead of reporting what it expected. Notes from earlier sessions, its own included, are leads to re-check, because I usually have several agents in the same repositories and what was true an hour ago often isn't.

I also split the work by what it costs to get wrong. Cheaper, faster models find things and quote them. The strongest model makes the decisions, and before it acts on something a cheaper one reported, it reads the cited lines itself. The cheap models save money, but the rule that matters is the second one: the model making the call never builds on a summary it hasn't checked. That [policy](https://github.com/ashtonian/dotfiles/blob/master/features/agents.delegation/home/.config/agent-delegation/policy.md) is public too.

## Shared machines need a scheduler

I run agents on a Mac mini with 16 GB of memory. In November it kernel-panicked two nights in a row. Several agents were testing the same Go library at once, each compile was taking four to five gigabytes, and the lock I'd written to stop agents fighting over the machine handed out CPU cores without looking at memory. It let in as many as four of those compiles at once on a machine that was already short.

The memory checks went in the day of the second panic. Heavy work now waits while free memory is under 30% or swap keeps growing, and each Go build gets a memory limit sized to its share of the machine. The lock also does the dull things: it admits work by how much CPU it's actually using rather than what it asked for, ends anything that has made no progress for half an hour, and puts a deadline on every run. It's the least impressive part of running agents and the one I'd least want to give up.

CI minutes are shared too, so in my busiest repositories agents gather a session's work into one branch and one pull request instead of opening one per change. Each agent works in its own copy of the repository on its own branch, set up by [gitstead](https://github.com/ashtonian/gitstead), which also backs up their uncommitted work.

## I keep the keys

An agent merges only when I tell it to. Anything that changes a live system, and anything posted to a project I don't own, waits for me to say yes. Commits are signed with my key and go out under my name, because I'm the one who answers for them.

Some of my repositories are public and some aren't, and an agent can't be trusted to remember which, so the tooling remembers for it. My home lab's infrastructure is a public repository with a private one beside it for everything specific to my network, and a check refuses any commit that would put a private value in the public one. Client names live in private overlays, and a check fails if one turns up in the public repository.

## Managing agents is still management

The worst day I've had with agents looked a lot like a bad day managing people. One agent was leading three others through a large change to a library. It reviewed every commit and added a requirement each time. Its messages only reached the others when they finished what they were working on, which could take forty minutes, so they kept building things it had already turned down. One decision went through four versions. By the end of the day about 21,000 lines were still sitting on two unmerged branches while main moved on four times.

The fix was to decide what done means before the work starts, send one complete message instead of a stream of corrections, push early and let CI run alongside, and review the pull request rather than every commit. I'd give a new tech lead the same advice.

Agents also stall in ways people mostly don't. They hang halfway through a command, or wait for a notification that never arrives. So anything long-running gets checked every ten minutes, and after an hour the agent stops polling and tells me where things stand.

## What it adds up to

The agents haven't gotten smarter since I started working this way. What changed is that their mistakes show up early, where they're cheap to fix, and that what lands is work I'd have accepted from a person. The [rules](https://github.com/ashtonian/dotfiles/blob/master/features/agents.rules/home/.claude/CLAUDE.md) are public if you want to borrow any of them. Most of them are there because something went wrong without them.
