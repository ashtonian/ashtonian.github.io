---
title: pkg/gowalker
weight: 50
group: libraries
stack: Go · standard library only
license: MIT
tagline: Struct-tag plumbing for libraries configured by tags.
summary: For Go libraries their users configure by tagging their own structs. gowalker finds the fields through nested sections, pointers and maps, applies your tag naming convention, caches what your library derives per type, and reads or writes values by path. Your library decides what the tags mean.
repo: https://github.com/ashtonian/pkg/tree/main/gowalker
---

## What it solves

Configuration loaders, row mappers, flag binders, redactors and validators all walk their users' structs the same way. They find the fields, follow nested sections, embedded structs, pointers, maps and slices, parse a tag, and then need that field list in several places that must agree on names. The standard library gives you `reflect` and leaves the rest to each library: it reads one struct's fields and one tag at a time, following sections, pointers and maps is up to you, and nothing you derive is kept between calls. `encoding/json` builds and caches exactly this kind of field list, but keeps it to itself.

gowalker is that layer as a library. It compiles a type once into a schema under your naming convention, caches it, and gives you three things on top: dotted paths that read and write through nested structs, maps and nil pointers; walks that carry the route from the root, so a tag on a section applies to everything inside it; and a cache for whatever your library derives from each type. [pkg/config]({{< relref "config" >}}) and [pkg/quarry]({{< relref "quarry" >}}) are built on it.

## Use it

```bash
go get github.com/ashtonian/pkg/gowalker@latest
```

A configuration library's users write a nested struct with a map of sections and a pointer they may leave nil, and mark a whole section as reloadable with one tag:

```go
type TLS struct {
    Cert string `koanf:"cert"`
    Key  string `koanf:"key" reload:"restart"`
}

type Listener struct {
    Addr string `koanf:"addr"`
    TLS  *TLS   `koanf:"tls"`
}

type Config struct {
    HTTP     Listener            `koanf:"http" reload:"live"`
    Backends map[string]Listener `koanf:"backends"`
    Workers  int
}
```

The library states its naming convention once, then builds its catalog of keys once per type. `Inherited` returns the nearest `reload` tag on the route, so `http.tls.cert` is live because its section is, and `http.tls.key` overrides it:

```go
var keys = gowalker.MustNew(gowalker.WithTaggedFields("koanf",
    gowalker.UntaggedName(strings.ToLower), // Workers -> workers
    gowalker.NestedFields(),                // sections nest: http.tls.cert
))

type entry struct{ key, reload string }

// Built on first use of each type, then shared across goroutines.
var catalogs = gowalker.NewTypeCache(keys, buildCatalog)

func buildCatalog(s *gowalker.Schema) ([]entry, error) {
    var entries []entry
    err := s.WalkType(func(v gowalker.TypeVisit) (gowalker.Control, error) {
        switch v.Shape.Kind() {
        case reflect.Struct, reflect.Pointer, reflect.Map:
            return gowalker.Continue, nil // a section: go on to its leaves
        }
        var parts []string
        for _, edge := range v.Route {
            switch edge.Kind {
            case gowalker.FieldEdge:
                parts = append(parts, edge.Field.Name())
            case gowalker.ElementEdge:
                parts[len(parts)-1] += "[*]"
            }
        }
        class, ok := v.Inherited("reload")
        if !ok {
            class = "restart"
        }
        entries = append(entries, entry{strings.Join(parts, "."), class})
        return gowalker.Continue, nil
    })
    return entries, err
}

catalog, err := catalogs.For[Config]()
```

```text
http.addr              live
http.tls.cert          live
http.tls.key           restart
backends[*].addr       restart
backends[*].tls.cert   restart
backends[*].tls.key    restart
workers                restart
```

Called four times, the build ran once. Loading a value then goes by path, through a map entry that doesn't exist yet and a nil `*TLS`, both created only when the write succeeds:

```go
// error checks left out
schema, err := keys.Compile[Config]() // cached by the engine
cert, err := schema.ResolveText(`backends["eu"].tls.cert`)

var cfg Config
before, err := cert.Get(cfg) // before.State is Missing, not a zero value
err = cert.Set(&cfg, "eu.pem",
    gowalker.WithMapAllocation(), gowalker.WithPointerAllocation())
fmt.Println(cfg.Backends["eu"].TLS.Cert) // eu.pem
```

Doing the same with `reflect` alone means writing the recursion, the route, the tag inheritance, the map write-back and the nil-pointer allocation yourself, and a cache keyed by type to avoid repeating it. Every library that reads struct tags ends up with its own copy.

## Good at

- Nested structs, embedded structs, pointers, maps, slices and values behind interfaces, in both paths and walks. A path such as `backends["eu"].tls.cert` uses `.` between fields, `["key"]` for map keys and `[0]` for indexes.
- Naming conventions: Go names, a tag such as `db`, `encoding/json`'s rules including embedded promotion and collisions, koanf-style nesting, or your own resolver. Two fields claiming one name fail with an error naming both.
- Caching at every level. The engine keeps compiled schemas (256 types by default, or unbounded for a program's fixed types), a schema keeps its accessors, and `NewTypeCache` keeps what your library builds from each type, including a build that failed. Its benchmarks measure no allocations for a cached schema, cached metadata, tag reads, or a read or write through a pointer.
- Reads that tell zero from nil from unreachable: `Present`, `Nil` or `Missing`.
- Writes that follow Go's assignment rules and change nothing when they fail, including the pointers they would have allocated. Lossless numeric conversion is an option.
- Strictness. A tag that `reflect` cannot read to its end, or that repeats a key, fails compilation, and a misspelt tag key can be caught rather than silently ignored.
- Bounded, safe reflection. Exported fields only, no `unsafe`, limits on types, fields and depth, and caches that are safe across goroutines.

## Not for

- Encoding or decoding a format; use `encoding/json` and its peers.
- Reading one tag of one known struct once, which `reflect` alone does.
- Deep copy, diff or mapping one struct onto another.
