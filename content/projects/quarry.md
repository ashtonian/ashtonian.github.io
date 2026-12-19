---
title: quarry
weight: 15
group: libraries
stack: Go · PostgreSQL, SQLite or CockroachDB · TypeScript SDK
license: MIT
tagline: Validated, tenant-scoped resource APIs from Go struct tags, on PostgreSQL, SQLite or CockroachDB.
summary: A Go library that turns struct tags into resource APIs. Filters, sorts, keyset pages, facets and patches are checked against the struct, scoped to the tenant and compiled to parameterized SQL for PostgreSQL, SQLite or CockroachDB.
repo: https://github.com/ashtonian/quarry
---

## What it solves

Every service with a list endpoint writes the same code again. Parse a filter, check the fields are allowed, add a sort and a cursor, scope it to the tenant, compile it to SQL without opening an injection hole. quarry makes that one declaration per resource; the application keeps its schema, its authorization and the scope each request runs under.

## Use it

```bash
go get github.com/ashtonian/quarry@latest github.com/ashtonian/quarry/quarrysql@latest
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

The scope comes from the server, never the request, so another tenant's rows are not found. The [example server](https://github.com/ashtonian/quarry/tree/main/examples/server) mounts the same resources over HTTP with authentication, facets and patches.

## Good at

- Client-shaped queries on multi-tenant resource APIs: nested filters, keyset pagination, facets, search and field masks, validated against the struct, with the tenant applied on every verb before any statement runs. A Go client, a TypeScript SDK and an OpenAPI 3.1 document come from the same declaration.

## Not for

- Joins and reports with a fixed shape, which belong in hand-written SQL or sqlc (quarry can share a transaction with them); offset paging and regular-expression filters, which it refuses by design.
- A frozen API. quarry is pre-1.0, and a minor release may change it.
