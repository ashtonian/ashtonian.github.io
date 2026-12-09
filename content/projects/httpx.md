---
title: pkg/httpx
weight: 40
group: libraries
stack: Go · net/http
license: MIT
tagline: Retries, circuit breaking and caching as http.RoundTripper layers.
summary: Resilience and HTTP standards for Go's own http.Client, as composable RoundTripper layers. Keep your client, requests and responses, and add only the layers you need.
repo: https://github.com/ashtonian/pkg/tree/main/httpx
---

## What it solves

Calling another service well takes more than `http.Get`: retries that only replay requests it is safe to replay, backoff that honours `Retry-After`, a breaker so a failing origin isn't hammered, cache revalidation, and credentials that only go to the host they belong to. Most libraries that offer this replace `net/http` with a client of their own. httpx keeps the standard client and adds each behaviour as a transport layer around the one you already have, so connection pooling, proxies, TLS, cookies and redirects stay yours.

## Use it

```bash
go get github.com/ashtonian/pkg/httpx
```

A complete client, from a compiled example:

```go
client, err := httpx.NewClient(
    httpx.WithCompression(),
    httpx.WithRetry(httpx.WithMaxAttempts(3)),
    httpx.WithCircuitBreaker(),
    httpx.WithTimeout(30*time.Second),
)
// client is a standard *http.Client with resilience built in
```

Or wrap an existing transport, layer by layer, from the README's quick start:

```go
// Layers are listed from innermost to outermost.
transport, err := httpx.NewChain(
    httpx.WithCompressionT(),
    httpx.WithRetryT(httpx.WithMaxAttempts(3),
        httpx.WithBackoff(100*time.Millisecond, time.Second, 2)),
).Build(http.DefaultTransport.(*http.Transport).Clone())

cache, err := httpx.NewCacheTransport(transport, nil) // Bounded private cache.
client := &http.Client{Transport: cache, Timeout: 10 * time.Second}
```

## The HTTP standards it follows

The cache and the retry layer follow the HTTP specifications, not a policy of their own, so a server's caching headers mean what the server intended.

- **Caching, RFC 9111, as a private cache.** Freshness comes from `max-age` or `Expires`, corrected by `Date` and `Age`. `no-cache` revalidates before every use, `no-store` is never stored, and `must-revalidate` forbids serving stale. A request's own `max-age`, `min-fresh`, `max-stale` and `only-if-cached` are honoured; `only-if-cached` answers from storage or with a 504, and never contacts the origin. `Vary` is matched, and `Vary: *` is never stored. `s-maxage` is ignored and there is no heuristic freshness, so a response without freshness information is stored only when it has a validator, and is revalidated every time it is used. A POST, PUT or DELETE through the cache invalidates that caller's stored response for the URL.
- **Conditional requests, RFC 9110.** A stored `ETag` is sent back as `If-None-Match`, and `Last-Modified` as `If-Modified-Since`. A `304 Not Modified` updates the stored headers, and the caller still gets the full `200` with its body. A request that already carries its own conditions passes through untouched, for a caller that wants the raw `304` or sends `If-Match` on a write.
- **Stale responses, RFC 5861.** `stale-while-revalidate` serves the stored copy while it refreshes in the background, and `stale-if-error` serves it when the origin fails. The response sets each, or the client sets a default.
- **`Cache-Status`, RFC 9211.** Every response says what the cache did: a hit, a miss it stored, a `304` revalidation, a stale fallback, or why it bypassed the cache.
- **Safe retries, RFC 9110.** Only idempotent methods are replayed, plus writes that carry an `Idempotency-Key` header. A `Retry-After` on a 429 or 503 sets the wait, and when that wait would run past the deadline the response comes back instead of a late retry.
- **Problem details, RFC 9457.** `application/problem+json` error bodies decode into an `*httpx.Problem` error with the type, title, status, detail and any extension members.
- **Content coding.** The compression layer asks for gzip and deflate (zlib framing, raw DEFLATE accepted too) and decodes them, and Brotli once its package is imported.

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

## Good at

- Safe retries. Idempotent methods by default, an idempotency key or explicit opt-in for writes, a replayable body, and backoff with jitter that honours `Retry-After`.
- Isolating failures. Breakers are per scheme, host and port, and rate and concurrency budgets are per origin.
- Caching that follows HTTP's rules (above), with each caller's entries kept apart: keys include `Authorization`, `Cookie` and any identity header you name.
- Outbound security: credentials bound to their origin, bearer-token refresh with one replay after a 401, and a dial-time check of the resolved address against an egress policy.

## Not for

- Failing over to another host or region. Retries and hedges repeat the same target; choosing a backup endpoint is the application's job.
- Limits shared across processes. Rate and concurrency budgets are per transport instance.
- Treating HTTP errors as Go errors. A 4xx or 5xx is still a response for the caller to check.
- A frozen API. It is pre-1.0, and a minor release may change it.
