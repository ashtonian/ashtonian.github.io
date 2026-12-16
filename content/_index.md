---
title: Ashton Kinslow
lede: I design and build distributed systems in Go, from message brokers and pipelines to the Kubernetes fleets they run on.
principles:
  - text: Measure before changing anything. Profiles, benchmarks and conformance suites decide, not intuition.
    evidence:
      - page: /projects/mqttv5
  - text: Make failure explicit. Validate before applying, fail closed, change all or nothing.
    evidence:
      - page: /projects/argo-fleet
      - page: /projects/pkg
  - text: Fix problems where they live, upstream when that is where the bug is.
    evidence:
      - page: /projects/vernemq
      - page: /open-source
  - text: Hold coding agents to the standard I would hold a team to. Written rules, evidence for every claim, and merges stay with me.
    evidence:
      - page: /working-with-agents
# Named in the home page's open-source line, in this order. Each must have merged
# pull requests shown in data/upstream.json, or the build fails.
featured:
  - repo: vernemq/vernemq
    name: VerneMQ
  - repo: influxdata/telegraf
    name: Telegraf
  - repo: benoitc/hackney
    name: hackney
  - repo: modernc-org/sqlite
    name: modernc.org/sqlite
---
