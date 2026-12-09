---
title: VerneMQ
weight: 10
group: tools
selected: true
stack: Erlang/OTP upstream · Shell, Terraform, Ansible, Docker
aliases: [/work/vernemq/]
tagline: Cluster fixes merged into an Erlang/OTP broker, and a chaos suite for testing them.
summary: Fixes contributed to VerneMQ, the Erlang/OTP MQTT broker, and a benchmark and chaos suite for testing its clusters under failure.
# Merged and open counts come from data/upstream.json, as the lists below do.
headline:
  upstream: merged
  repos: [vernemq/vernemq, vernemq/docker-vernemq]
  label: PRs merged upstream
facts:
  - label: Merged upstream
    upstream: merged
    repos: [vernemq/vernemq, vernemq/docker-vernemq]
  - label: Open upstream
    upstream: open
    repos: [vernemq/vernemq, vernemq/docker-vernemq]
  - label: Chaos scenarios
    value: "11"
repo: https://github.com/ashtonian/vernemq-stress-test
---

## What it solves

A VerneMQ cluster has to stay correct while nodes fail, restart, partition and rejoin. Those failures are hard to reproduce on a laptop and easy to miss in unit tests.

## Use it

The [stress suite](https://github.com/ashtonian/vernemq-stress-test) runs the same scenarios on AWS (Terraform and Ansible) or locally in Docker. Locally, it builds VerneMQ from a repository and ref, starts a cluster and runs the scenarios against it:

```bash
cd local
./run_local_bench.sh --repo https://github.com/vernemq/vernemq.git --ref v2.1.2 --scenarios all
```

An A/B comparison of an upstream release against a branch carrying a fix:

```bash
./run_ab_comparison.sh \
    --baseline-repo https://github.com/vernemq/vernemq.git \
    --baseline-ref v2.1.2 \
    --candidate-repo https://github.com/your-org/vernemq.git \
    --candidate-ref my-feature-branch
```

## Approach

- A benchmark and chaos suite provisions clusters on AWS with Terraform and Ansible, or runs the same scenarios locally in Docker, and drives load with emqtt-bench.
- Eleven scenarios: baseline throughput, node failure recovery, connection storms, node flapping, graceful shutdown, network partitions, slow nodes, rolling upgrades, cluster rebalance, netsplit recovery and subscription storms.
- Any git ref can be benchmarked, so a change is measured A/B against the release it modifies, or across several versions at once.

## Good at

- Reproducing cluster failures on demand: node loss, partitions, slow nodes, flapping and rolling upgrades, the same way every run.
- Measuring a fix against the release it changes, or several versions side by side.
- Starting on a laptop. The Docker mode needs no cloud account.

## Not for

- Every scenario in Docker. Network partitions, slow nodes and rolling upgrades run only on AWS, and the three integration scenarios need features still in review upstream.
- Unattended use. It has no CI of its own and was last changed in March 2026.

## Merged upstream

Into the broker, vernemq/vernemq:

{{< upstream repo="vernemq/vernemq" >}}

Webhooks over Unix sockets failed because of a bug in hackney, VerneMQ's HTTP client, so that fix went into hackney ([benoitc/hackney#997](https://github.com/benoitc/hackney/pull/997)) and VerneMQ took the release.

Into the container image and chart, vernemq/docker-vernemq:

{{< upstream repo="vernemq/docker-vernemq" >}}

## In review

Cluster auto-balancing, dynamic gossip, a fix for subscription loss under concurrent subscribes, modern TLS cipher suites, faster shared-subscription selection, exponential backoff for inter-node connects, and a read-only root filesystem for the chart's StatefulSet.
