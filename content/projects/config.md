---
title: pkg/config
weight: 30
group: libraries
stack: Go · built on koanf
license: MIT
tagline: Typed, layered configuration; validated, hot-reloaded, redacted.
summary: Typed configuration for Go services. One tagged struct declares every key, default, validation rule, environment name and secret, and one pipeline loads defaults, files, environment variables and flags into it.
repo: https://github.com/ashtonian/pkg/tree/main/config
---

## What it solves

A service's configuration usually lives in several places that drift apart: the struct, the defaults, the environment variable names, the flag help, the example file and whatever redacts secrets in logs. Here the tagged struct is the only definition. Environment names, flag help, usage tables, starter files and a JSON Schema are derived from it, and a reload that fails validation leaves the running configuration in place.

## Use it

```bash
go get github.com/ashtonian/pkg/config
```

A whole service, condensed from the [cookbook's service recipe](https://github.com/ashtonian/pkg/blob/main/config/examples/cookbook/service/main.go), which the repository compiles and tests. One struct gives the file keys, environment variables, command-line flags, defaults, validation and help. A reloader applies the settings that can change while it runs, and reports the rest as waiting for a restart.

```go
type HTTPConfig struct {
    Addr              string        `koanf:"addr" default:":8080" desc:"Listen address"`
    ReadHeaderTimeout time.Duration `koanf:"read_header_timeout" default:"5s" validate:"min=1ms" desc:"Time to read request headers"`
    ShutdownTimeout   time.Duration `koanf:"shutdown_timeout" default:"15s" validate:"min=1ms" desc:"Drain deadline on SIGTERM"`
}

type LogConfig struct {
    Level string `koanf:"level" default:"info" validate:"oneof=debug info warn error" desc:"Log level"`
}

// The struct is the whole schema. embed and prefix are Kong's: they turn each
// section into flags such as --http-addr and --log-level.
type AppConfig struct {
    HTTP       HTTPConfig `koanf:"http" embed:"" prefix:"http-"`
    Log        LogConfig  `koanf:"log" embed:"" prefix:"log-"`
    Greeting   string     `koanf:"greeting" default:"hello" desc:"What GET / answers"`
    AdminToken string     `koanf:"admin_token" validate:"required" kong:"-"` // file or APP_ADMIN_TOKEN only
}

// Validate holds the rule no tag states. It runs on every load and reload.
func (c *AppConfig) Validate() error {
    trimmed := strings.TrimSpace(c.Greeting)
    if trimmed == "" {
        err := errors.New("greeting must not be blank")
        return err
    }
    return nil
}
```

The file, `APP_*` variables and flags load while Kong parses the command line. Each applier names the keys it can apply live; a changed key that no applier covers, here anything under `http`, is reported as waiting for a restart:

```go
var zero AppConfig
levelKey, err := config.KeyOf(&zero, &zero.Log.Level) // "log.level", resolved from the field itself
if err != nil {
    return nil, err
}
// greetingKey and tokenKey come from KeyOf the same way; sources returns the
// config file's option, and level is the logger's slog.LevelVar.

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
        config.WithApplier(config.Applier[AppConfig]{
            Name:     "handlers",
            Prefixes: []string{greetingKey, tokenKey},
            Apply: func(context.Context, config.ApplyEvent[AppConfig]) (config.ApplyResult, error) {
                return config.ApplyResult{}, nil // handlers read reloader.Config() per request
            },
        }),
    ),
}
```

The flags and their help come from the same tags:

```console
$ service serve --help
      --http-addr=":8080"        Listen address (config: http.addr; env:
                                 APP_HTTP_ADDR)
      --http-read-header-timeout=5s
                                 Time to read request headers (config:
                                 http.read_header_timeout; env:
                                 APP_HTTP_READ_HEADER_TIMEOUT)
      --http-shutdown-timeout=15s
                                 Drain deadline on SIGTERM (config:
                                 http.shutdown_timeout; env:
                                 APP_HTTP_SHUTDOWN_TIMEOUT)
      --log-level="info"         Log level (config: log.level; env:
                                 APP_LOG_LEVEL)
      --greeting="hello"         What GET / answers (config: greeting; env:
                                 APP_GREETING)
```

A missing secret stops the load and names the key, never a value. Printing the effective configuration redacts it:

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

While it serves, edits to `service.yaml` reload on their own. The service's log shows three edits: the greeting changed, an invalid level was rejected and left the running configuration in place, and a new listen address waits for a restart (timestamps and file path left out):

```json
{"level":"INFO","msg":"config reloaded","trigger":"file_change","generation":2,"changed_keys":["greeting"]}
{"level":"ERROR","msg":"config reload failed","trigger":"file_change","error":"configuration reload failed: validating config: configuration validation failed: log.level(oneof=debug info warn error)"}
{"level":"INFO","msg":"config reloaded","trigger":"file_change","generation":3,"changed_keys":["http.addr","log.level"],"pending_restart":["http.addr"]}
```

`service template` writes a starter file with every key's default, type and variable name, and `service schema` writes the file's JSON Schema for an editor. The README's [quick start](https://github.com/ashtonian/pkg/tree/main/config#quick-start) is the minimal version: one struct and `config.Load`.

## Good at

- Long-running services. Reloads come from file watches, polling or signals; a reload that fails validation keeps the previous configuration live, and appliers push changes into running subsystems and report the keys that still need a restart.
- Catching mistakes at load. An unknown key fails with a suggestion, such as `server.prot (did you mean server.port?)`, and validation runs on the merged result of every source.
- Saying where a value came from. Redacted printing, diffs, provenance, a starter file, a usage table and a JSON Schema all come from the struct.
- Kubernetes. The file watch follows a ConfigMap's symlink swap.

## Not for

- Formats beyond YAML and JSON without adding a koanf parser, or remote stores and secret managers without writing the provider.
- Editing a key at runtime that an environment variable or flag already set: those pin the key for the life of the process.
- A frozen API. It is pre-1.0, and a minor release may change it.
