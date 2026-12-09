---
title: pkg/quarry
weight: 20
group: libraries
stack: Go · SQLite, PostgreSQL, CockroachDB or memory
license: MIT
tagline: Resource APIs from Go struct tags, on SQL or in memory.
summary: Declare a resource once with Go struct tags, and quarry parses and validates the filters, sorts, pages, searches, facets and patches clients send, runs them on the database the configuration names, and serves them as one HTTP contract with Go and TypeScript clients.
repo: https://github.com/ashtonian/pkg/tree/main/quarry
---

## What it solves

Most services hand-write the same list endpoint many times: parse a filter, check the fields are allowed, add a sort and a cursor, scope it to the tenant, and compile it to SQL without opening an injection hole. Quarry makes that one declaration per resource. Struct tags say which fields a client may filter, sort, patch or facet on; quarry turns a request into parameterized SQL in the provider's dialect, or evaluates it in Go on the memory provider. The application keeps its schema, its authorization and the scope each request runs under.

## Use it

```bash
go get github.com/ashtonian/pkg/quarry@latest github.com/ashtonian/pkg/quarry/quarrysql@latest
```

From the README's quick start, which runs on an in-memory SQLite database and is compiled and checked as an example test:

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

The scope comes from the server, never the request, so another tenant's rows are not found. The repository's [example server](https://github.com/ashtonian/pkg/tree/main/quarry/examples/server) mounts the same resources over HTTP with authentication, facets and patches on whichever provider its settings name.

## Good at

- Client-shaped queries on resource APIs: nested filters, keyset pagination, facets, search, field masks and related rows, all validated against what the struct declares.
- Multi-tenant services. Each resource declares whose rows it holds, and the tenant is applied on every verb before any statement runs.
- Choosing the database by configuration. SQLite, PostgreSQL, CockroachDB and an in-memory provider share one API, and the memory provider builds for WebAssembly (`GOOS=wasip1`).
- Clients and descriptions from the same declaration: a dependency-free Go client, a TypeScript SDK and an OpenAPI 3.1 document.

## Not for

- Queries with a different shape. Joins and reports the application fixes belong in hand-written SQL or sqlc, which quarry can share a transaction with.
- A stable API yet. It is pre-1.0 and moving quickly; minor releases may change the Go API or the query grammar.
- Offset paging and regular-expression filters, which it refuses by design.
