---
title: pkg
weight: 20
group: libraries
stack: Go · net/http · SQLite, PostgreSQL, CockroachDB or memory
license: MIT
aliases: [/projects/config/, /projects/httpx/, /projects/quarry/, /projects/gowalker/]
tagline: The Go libraries my services share. Typed configuration, HTTP client layers and resource APIs.
summary: The Go libraries my services are built on, each its own module. config loads one tagged struct from files, environment and flags and reloads it safely; httpx adds retries, circuit breaking and standards-following caching to Go's own http.Client; quarry turns struct tags into validated, tenant-scoped list and patch APIs on SQL or in memory.
repo: https://github.com/ashtonian/pkg
---

## What it solves

Three problems every service I write runs into, solved once and versioned separately so a service takes only what it uses.

- **Configuration that drifts.** A service's configuration usually lives in several places that drift apart: the struct, the defaults, the environment variable names, the flag help, the example file and whatever redacts secrets in logs. In config the tagged struct is the only definition. Environment names, flag help, starter files and a JSON Schema are derived from it, and a reload that fails validation leaves the running configuration in place.
- **Calling other services well.** That takes more than `http.Get`: retries that only replay what is safe to replay, backoff that honours `Retry-After`, a breaker so a failing origin isn't hammered, cache revalidation, credentials that only go to their own host. Most libraries that offer this replace `net/http` with a client of their own. httpx keeps the standard client and adds each behaviour as a transport layer around the one you already have.
- **The same list endpoint, written again.** Parse a filter, check the fields are allowed, add a sort and a cursor, scope it to the tenant, compile it to SQL without opening an injection hole. quarry makes that one declaration per resource; the application keeps its schema, its authorization and the scope each request runs under.

## Use it

### config

```bash
go get github.com/ashtonian/pkg/config
```

Condensed from the [cookbook's service recipe](https://github.com/ashtonian/pkg/blob/main/config/examples/cookbook/service/main.go), which the repository compiles and tests. One struct gives the file keys, environment variables, flags, defaults, validation and help:

```go
type HTTPConfig struct {
    Addr              string        `koanf:"addr" default:":8080" desc:"Listen address"`
    ReadHeaderTimeout time.Duration `koanf:"read_header_timeout" default:"5s" validate:"min=1ms" desc:"Time to read request headers"`
    ShutdownTimeout   time.Duration `koanf:"shutdown_timeout" default:"15s" validate:"min=1ms" desc:"Drain deadline on SIGTERM"`
}

type LogConfig struct {
    Level string `koanf:"level" default:"info" validate:"oneof=debug info warn error" desc:"Log level"`
}

// embed and prefix are Kong's: they turn each section into flags such as
// --http-addr and --log-level.
type AppConfig struct {
    HTTP       HTTPConfig `koanf:"http" embed:"" prefix:"http-"`
    Log        LogConfig  `koanf:"log" embed:"" prefix:"log-"`
    Greeting   string     `koanf:"greeting" default:"hello" desc:"What GET / answers"`
    AdminToken string     `koanf:"admin_token" validate:"required" kong:"-"` // file or APP_ADMIN_TOKEN only
}
```

A reloader applies the settings that can change while the service runs. Each applier names the keys it covers; a changed key no applier covers, here anything under `http`, is reported as waiting for a restart:

```go
var zero AppConfig
levelKey, err := config.KeyOf(&zero, &zero.Log.Level) // "log.level", resolved from the field itself
if err != nil {
    return nil, err
}

options := []kong.Option{
    kongprovider.LoadReloader(ctx, &cli.Serve.AppConfig, []string{"APP"}, sources,
        config.WithFileWatch(0),                 // follows a ConfigMap's symlink swap too
        config.WithSignalReload(syscall.SIGHUP),
        config.WithApplier(config.Applier[AppConfig]{
            Name:         "log",
            Prefixes:     []string{levelKey},
            ApplyInitial: true,
            Apply: func(_ context.Context, ev config.ApplyEvent[AppConfig]) (config.ApplyResult, error) {
                err := level.UnmarshalText([]byte(ev.Desired.Log.Level))
                return config.ApplyResult{}, err
            },
        }),
    ),
}
```

A missing secret stops the load and names the key, never a value, and printing the effective configuration redacts it:

```console
$ service print
service: error: validating config: configuration validation failed: admin_token(required)
$ APP_ADMIN_TOKEN=t0ken service print --log-level debug
http:
  addr: :8080
  read_header_timeout: 5s
  shutdown_timeout: 15s
log:
  level: debug
greeting: hello
admin_token: '[REDACTED]'
```

While it serves, edits to its file reload on their own. Three edits: the greeting changed, an invalid level was rejected and left the running configuration in place, and a new listen address waits for a restart:

```json
{"level":"INFO","msg":"config reloaded","trigger":"file_change","generation":2,"changed_keys":["greeting"]}
{"level":"ERROR","msg":"config reload failed","trigger":"file_change","error":"configuration reload failed: validating config: configuration validation failed: log.level(oneof=debug info warn error)"}
{"level":"INFO","msg":"config reloaded","trigger":"file_change","generation":3,"changed_keys":["http.addr","log.level"],"pending_restart":["http.addr"]}
```

### httpx

```bash
go get github.com/ashtonian/pkg/httpx
```

A complete client, or the same layers around a transport you already have:

```go
client, err := httpx.NewClient(
    httpx.WithCompression(),
    httpx.WithRetry(httpx.WithMaxAttempts(3)),
    httpx.WithCircuitBreaker(),
    httpx.WithTimeout(30*time.Second),
)

// Layers are listed from innermost to outermost.
transport, err := httpx.NewChain(
    httpx.WithCompressionT(),
    httpx.WithRetryT(httpx.WithMaxAttempts(3),
        httpx.WithBackoff(100*time.Millisecond, time.Second, 2)),
).Build(http.DefaultTransport.(*http.Transport).Clone())

cache, err := httpx.NewCacheTransport(transport, nil) // Bounded private cache.
client := &http.Client{Transport: cache, Timeout: 10 * time.Second}
```

### quarry

```bash
go get github.com/ashtonian/pkg/quarry@latest github.com/ashtonian/pkg/quarry/quarrysql@latest
```

From the README's quick start, which runs on an in-memory SQLite database and is checked as an example test:

```go
type Device struct {
    ID       string `json:"id"        db:"id"        quarry:"filter,sort"`
    TenantID string `json:"tenant_id" db:"tenant_id"`
    Name     string `json:"name"      db:"name"      quarry:"filter,sort,patch"`
    Status   string `json:"status"    db:"status"    quarry:"filter,patch" enum:"active,offline"`
}

devices := quarry.MustNew[Device](db.Provider(), "devices", quarry.TenantColumn("tenant_id"), quarry.PageSize(25, 100))
scope := quarry.Scope{Tenant: "t1"}

// The query string a client sends to a list endpoint.
q, _ := url.ParseQuery(`status=active&filter={"name":{"$ne":"spare"}}&sort=name&page_size=10`)
req, err := devices.ParseList(q)
page, err := devices.List(ctx, req, scope)

patch, err := devices.ParseMergePatch([]byte(`{"status":"offline"}`))
res, err := devices.Update(ctx, patch, quarry.ByID("d1"), scope)
```

The scope comes from the server, never the request, so another tenant's rows are not found. The [example server](https://github.com/ashtonian/pkg/tree/main/quarry/examples/server) mounts the same resources over HTTP with authentication, facets and patches.

## Good at

- **config:** long-running services. Reloads come from file watches, polling or signals, a reload that fails validation keeps the previous configuration live, and an unknown key fails with a suggestion such as `server.prot (did you mean server.port?)`.
- **httpx:** safe retries (idempotent methods by default, an idempotency key or explicit opt-in for writes), breakers and budgets per origin, caching that follows HTTP's rules with each caller's entries kept apart, and credentials bound to their origin.
- **quarry:** client-shaped queries on multi-tenant resource APIs: nested filters, keyset pagination, facets, search and field masks, validated against the struct, with the tenant applied on every verb before any statement runs. A Go client, a TypeScript SDK and an OpenAPI 3.1 document come from the same declaration.

## Not for

- **config:** formats beyond YAML and JSON without adding a koanf parser, or remote stores and secret managers without writing the provider.
- **httpx:** failing over to another host or region, or rate limits shared across processes. Retries repeat the same target, and budgets are per transport.
- **quarry:** joins and reports with a fixed shape, which belong in hand-written SQL or sqlc (quarry can share a transaction with them); offset paging and regular-expression filters, which it refuses by design.
- A frozen API. All three are pre-1.0, and a minor release may change them.

## The HTTP standards httpx follows

The cache and the retry layer follow the HTTP specifications, not a policy of their own, so a server's caching headers mean what the server intended.

- **Caching, RFC 9111, as a private cache.** Freshness comes from `max-age` or `Expires`, corrected by `Date` and `Age`. `no-cache` revalidates before every use, `no-store` is never stored, and `must-revalidate` forbids serving stale. `Vary` is matched, and `Vary: *` is never stored. There is no heuristic freshness, so a response without freshness information is stored only when it has a validator, and is revalidated every time it is used.
- **Conditional requests, RFC 9110.** A stored `ETag` goes back as `If-None-Match`, and `Last-Modified` as `If-Modified-Since`. A `304 Not Modified` updates the stored headers, and the caller still gets the full `200` with its body.
- **Stale responses, RFC 5861.** `stale-while-revalidate` serves the stored copy while it refreshes in the background, and `stale-if-error` serves it when the origin fails.
- **`Cache-Status`, RFC 9211.** Every response says what the cache did: a hit, a miss it stored, a `304` revalidation, a stale fallback, or why it bypassed the cache.
- **Safe retries, RFC 9110.** Only idempotent methods are replayed, plus writes that carry an `Idempotency-Key`. A `Retry-After` on a 429 or 503 sets the wait, and when that wait would run past the deadline the response comes back instead of a late retry.
- **Problem details, RFC 9457.** `application/problem+json` error bodies decode into an `*httpx.Problem` error.

What that looks like against a test server whose `/profile` sends `ETag: "v1"` with `Cache-Control: no-cache`, and whose `/prices` sends `max-age=1, stale-if-error=60` and then starts failing. This is the output of a short program against httpx v0.6.1:

```text
client: GET /profile
  origin: GET /profile If-None-Match=""
  client got: 200 {"name":"Ada"}  Cache-Status: httpx; fwd=miss; stored
client: GET /profile
  origin: GET /profile If-None-Match="\"v1\""
  client got: 200 {"name":"Ada"}  Cache-Status: httpx; fwd=stale; fwd-status=304
client: GET /prices
  origin: GET /prices -> 200
  client got: 200 {"usd":1}  Cache-Status: httpx; fwd=miss; stored
client: GET /prices
  client got: 200 {"usd":1}  Cache-Status: httpx; hit
(1.1 s later, the origin starts failing)
client: GET /prices
  origin: GET /prices -> 503
  client got: 200 {"usd":1}  Cache-Status: httpx; hit; detail=stale-if-error
```

The second `/profile` cost the origin a `304` with no body; the second `/prices` never reached it; and when the origin failed, the caller still got the last good response, marked as stale.
