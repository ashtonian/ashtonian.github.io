---
title: mqttv5
weight: 10
group: libraries
selected: true
stack: Go · standard library core
license: Apache-2.0
aliases: [/work/mqttv5/]
tagline: A complete MQTT v5 client for Go, with failover, fan-out and durable delivery across brokers.
summary: A complete MQTT v5 client for Go. Reconnects, session resumption and durable publishing are built in, and three composable patterns span many brokers. Standard library only at its core.
headline:
  value: "3"
  label: multi-broker patterns
facts:
  - label: Multi-broker patterns
    value: "3"
  - label: Brokers in conformance CI
    value: "3"
  - label: Allocations, QoS 0 publish
    value: "0"
  - label: Receive CPU against autopaho, QoS 1
    value: "−59%"
  - label: File queue against autopaho's, 1,000 queued
    value: "52× faster"
repo: https://github.com/ashtonian/mqttv5
---

## What it solves

MQTT applications keep rebuilding the same supervision layer: reconnects, session resumption, redelivery of in-flight messages and re-subscription. Each part is easy to get subtly wrong, and it gets harder once an application talks to more than one broker. At high message rates, allocations on the publish path also show up as latency and garbage-collection load.

mqttv5 puts that layer inside the client. Every `Client` supervises its own connection, delivery is the caller's choice of channels, bounded queues or callbacks with manual acknowledgement, and publishing can survive broker outages and process restarts.

## Use it

```bash
go get github.com/ashtonian/mqttv5
docker run -d -p 1883:1883 eclipse-mosquitto mosquitto -c /mosquitto-no-auth.conf
```

Connect, subscribe and publish. This is the README's quickstart, which the repository's tests compile and run against real brokers:

```go
cli, err := mqttv5.New(
    mqttv5.WithBroker("mqtt://localhost:1883"),
    mqttv5.WithClientID("quickstart"),
)
if err != nil {
    log.Fatal(err)
}
if err := cli.Connect(ctx); err != nil {
    log.Fatal(err)
}
defer cli.Disconnect(ctx)

// Reconnects, session resumption and re-subscription happen underneath.
msgs, _, err := cli.Subscribe(ctx, []mqttv5.TopicFilter{{Topic: "sensors/#", QoS: 1}})
if err != nil {
    log.Fatal(err)
}

err = cli.Publish(ctx, mqttv5.PublishOptions{Topic: "sensors/a1", QoS: 1, Payload: []byte("22.5")})
if err != nil {
    log.Fatal(err)
}

m := <-msgs
fmt.Printf("%s: %s\n", m.Topic, m.Payload)
_ = m.Ack() // the broker gets its PUBACK once the message is acked
```

## Multiple brokers

One connection reaches one broker. Services outgrow that for two different reasons, and each gets its own API. A third covers publishing faster than one connection allows:

| Need | API | Connections |
|---|---|---|
| Fail over among interchangeable brokers or cluster nodes | `WithBrokers` | One at a time |
| Reach independent brokers that hold separate data | `ClientGroup` | One per member, all live |
| Publish faster to the same broker or brokers | `WithPublisherPool` | Extra publish-only connections |

**Failover** is one option. The client keeps one session identity and moves to whichever broker is up; `FailoverPriority` treats the list as a primary and its standbys, trying the primary first on every reconnect, `SetBrokers` changes the list at runtime, and MQTT 5 server redirects can be followed. The [failover example](https://github.com/ashtonian/mqttv5/tree/main/examples/failover) runs two brokers in Docker: stop the one the client reports and watch it move.

```go
cli, err := mqttv5.New(
    mqttv5.WithBrokers("mqtt://127.0.0.1:1883", "mqtt://127.0.0.1:1884"),
    mqttv5.WithClientID("mqttv5-failover"),
)
```

**Parallel sessions** are for brokers that don't share data: devices split across clusters, a broker per site or region, or a fleet moving from one broker to another. A `ClientGroup` holds a live session on each. A publish goes to all of them, one in turn, or one chosen by a hash of the topic; a merged subscription hears from all of them, and each acknowledgement goes back to the broker that delivered the message. Members are full clients, so each can fail over within its own cluster. Here a command service reaches devices on either of two clusters without knowing which one a device is on:

```go
svc, _ := mqttv5.NewClientGroup(
    []mqttv5.GroupMember{
        {Name: "a", Brokers: []string{"mqtts://a-1.example.com:8883", "mqtts://a-2.example.com:8883"}},
        {Name: "b", Brokers: []string{"mqtts://b-1.example.com:8883", "mqtts://b-2.example.com:8883"}},
    },
    mqttv5.WithGroupSharedOpts(
        mqttv5.WithClientID("command-service"),
        mqttv5.WithCleanStart(false),
        mqttv5.WithSessionExpiry(60*60),
        mqttv5.WithRetryInitialConnect(), // a cluster down at start is tried again
    ),
    mqttv5.WithGroupSuccess(mqttv5.GroupSuccessAny), // one cluster down fails no command
)
// Replies from devices on either cluster, in one channel.
replies, _, _ := svc.Subscribe(ctx, []mqttv5.TopicFilter{{Topic: "devices/+/reply", QoS: 1}})
```

A **publish pool** adds publish-only connections, each with its own QoS 1/2 window, so a slow subscriber holds up no publish, and a broker across a WAN can be kept busy. Routing by topic keeps each topic in order.

The three compose, and the [recipes](https://github.com/ashtonian/mqttv5/blob/main/docs/recipes.md) build on them: an at-least-once bridge that loses nothing when it crashes, regional high availability, quorum writes that succeed once two of three brokers acknowledge, sharding with fan-in, a durable outbox, brokers from service discovery, and consumers scaled out with shared subscriptions.

## What it adds over autopaho

[autopaho](https://github.com/eclipse-paho/paho.golang/tree/master/autopaho), the connection supervisor for Eclipse's paho.golang, is the usual MQTT v5 choice in Go. mqttv5 differs in these ways:

- **The supervisor is the client.** Reconnect, in-flight replay and re-subscription are always on, with no second package to wire up.
- **Delivery the caller chooses.** Channels, bounded queues or callbacks, with manual acknowledgement. A delivered message owns its topic, payload and properties, so it is safe to keep.
- **Backpressure per subscription.** A consumer that falls behind loses QoS 0 messages but never QoS 1 or 2; the broker's flow control holds those back.
- **Pipelined publishing from one goroutine.** `PublishAsync` returns a result to wait on, so one goroutine keeps many QoS 1/2 messages in flight. autopaho's `Publish` returns only with the acknowledgement, so it needs a goroutine per message in flight.
- **A durable queue that reports outcomes.** `QueuePublisher` removes a message only once the broker acknowledges it and sends one it gives up on to a dead-letter callback. autopaho's queue reports no outcome and removes a message once it is written. The file queue is a B+tree, where autopaho's scans its directory for every message.
- **Typed payloads.** `SubscribeAs[Reading]` delivers decoded values and `PublishValue` encodes them and sets the MQTT 5 content type.
- **Parallel sessions and publish pools**, described above.
- **WebSocket and QUIC transports** as optional modules. Neither Paho client ships QUIC.

## Performance against Paho

The [benchmark suite](https://github.com/ashtonian/mqttv5/tree/main/benchmarks#results) writes each scenario once against an adapter per library, so every client runs the same workload against the same pinned mosquitto 2.1.2 broker. paho here is Eclipse's MQTT 3.1.1 client, the most widely used Go client. Each figure is the median of 10 runs on an Apple M2 Max, recorded 16 November 2026; the suite reports a difference only where it is statistically significant (Mann-Whitney U, p < 0.05). Compare libraries within a table, not absolute times across machines.

Allocations per publish, 1 KiB payload:

| QoS | mqttv5 | autopaho (v5) | paho (v3.1.1) |
|---|--:|--:|--:|
| 0 | **0** | 15 | 23 |
| 1 | **4** | 53 | 42 |
| 2 | **5** | 92 | 62 |

CPU time per message, 1 KiB payload:

| Operation | mqttv5 | autopaho (v5) | paho (v3.1.1) |
|---|--:|--:|--:|
| Publish, QoS 0 | **7.5 µs** | 8.2 µs | 16.4 µs |
| Publish, QoS 1 | **44.5 µs** | 51.7 µs | 50.7 µs |
| Publish, QoS 2 | **74.7 µs** | 89.8 µs | 96.4 µs |
| Receive, QoS 0 | **3.1 µs** | 9.8 µs | 9.5 µs |
| Receive, QoS 1 | **12.6 µs** | 30.5 µs | 43.1 µs |

Many publishers on one client, CPU per acknowledged QoS 1 message of 256 bytes. One goroutine with 64 messages in flight through `PublishAsync` costs 6.2 µs, against paho's 31.1 µs; autopaho has no equivalent.

| Publishers | mqttv5 | autopaho (v5) | paho (v3.1.1) |
|---|--:|--:|--:|
| 8 | **19.6 µs** | 37.3 µs | 37.0 µs |
| 64 | **7.6 µs** | 44.9 µs | 35.4 µs |

Store-and-forward, time per delivered QoS 1 message of 256 bytes with a steady backlog in the queue. autopaho's file queue gets slower as the backlog grows; mqttv5's doesn't:

| Queue | mqttv5 | autopaho (v5) |
|---|--:|--:|
| Memory, 1,000 queued | **14.9 µs** | 19.1 µs |
| File, 100 queued | **42.8 µs** | 375.6 µs |
| File, 1,000 queued | **41.9 µs** | 2,171 µs |

Under failure:

- **Reconnect.** With the connection cut and 20 QoS 1 messages in flight, all 20 reach the subscriber in 2.5 ms, against autopaho's 3.8 ms. Neither reports a false error.
- **A stalled consumer.** With 200,000 messages of 1 KiB arriving at a consumer that has stopped, autopaho keeps reading into a channel 65,535 deep and holds about 90 MiB at QoS 0. mqttv5's callback subscriber pushes back on the broker and holds 3 KiB, delivering everything once it resumes. A channel subscriber keeps its 64-message bound and counts the QoS 0 messages it drops. At QoS 1 no library drops anything.

Where it doesn't lead: round-trip times are 8–21% faster where the difference is significant and within the noise elsewhere, and latency at a fixed send rate is indistinguishable at the 99th percentile on this host. paho is faster in wall time with 64 concurrent publishers (11.4 µs against 13.8 µs) because MQTT 3.1.1 has no receive window and so isn't held to the broker's limit of 20 in flight; it spends 4.7 times the CPU doing it.

## Good at

- Long-running clients on devices and services that have to ride out broker restarts and network loss without reconnect code of their own.
- Fleets spread across brokers: failover within a cluster, parallel sessions across clusters, sites or regions, and moving devices from one broker to another while publishing to both.
- High message rates. Decoding a PUBLISH of up to 64 KiB allocates nothing once its pools are warm, and receiving costs between a fifth and two-fifths of the CPU the Paho clients spend.
- Keeping messages through outages and restarts, with a file-backed publish queue and session store that drop a message only once the broker acknowledges it.
- A small dependency footprint. The core is standard library only; JSON and msgpack codecs, file persistence, WebSocket and QUIC transports, and OCSP and CRL revocation checks are optional submodules.

## Not for

- MQTT 3.1.1 brokers. It speaks MQTT v5 only.
- Code that needs a frozen API. It is pre-1.0, and a minor release may change the API.
- Exactly-once delivery across a lost session. If the broker loses the session, unacknowledged messages are republished, so a duplicate is possible. Failing over to a broker outside the same cluster counts as a lost session.

## Testing

A conformance suite runs against mosquitto and EMQX on every change and against HiveMQ CE nightly, covering shared subscriptions, subscription identifiers, topic aliases in both directions, session expiry and resumption, the Will, server redirects and enhanced authentication. Model-based tests run nightly with new seeds, and a soak test alongside them.
