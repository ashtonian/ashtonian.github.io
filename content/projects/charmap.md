---
title: charmap
weight: 40
group: tools
stack: Go CLI · container image
license: GPL-3.0
tagline: Injects each cluster's own context into its GitOps rendering.
summary: The tool that lets a cluster's own context drive its GitOps rendering. Paired with argocd-lovely-plugin in an Argo CD plugin, it fills values from the cluster, such as a site number in a ConfigMap or Secret, into the manifests before Kustomize or Helm render them, all or nothing.
repo: https://github.com/ashtonian/charmap
---

## What it solves

A fleet of clusters runs the same manifests with a few values that differ per cluster: a site number, a region, a cluster name, an endpoint. Those values already live in the cluster, in a ConfigMap or Secret written when it was provisioned or kept current by External Secrets. Getting them into the GitOps render usually means a Git change per cluster, or per-cluster Helm values and overlays that multiply with the fleet.

charmap runs inside Argo CD's config management plugin, ahead of [argocd-lovely-plugin](https://github.com/crumbhole/argocd-lovely-plugin), which then runs Kustomize or Helm. It fills `<::KEY::>` tokens with the cluster's own values, so the same repository renders correctly on every cluster, whether a fleet keeps one repository for all of them or one per cluster. Adding a cluster or a value changes nothing in Git. Substitution is all or nothing: a missing or malformed value fails the sync with its file, line and column, instead of rendering an empty string into a cluster.

## Use it

Build the plugin sidecar with charmap in it:

```dockerfile
FROM docker.io/ashtonian/charmap:2.0.0@sha256:74df476a9a2dd40e46c550935da25e76bbc75e308b383e03061c91c23a6bdabc AS charmap
FROM ghcr.io/crumbhole/argocd-lovely-plugin-cmp:v2.0.0@sha256:7fb7711233d2aa76505bca5930b056bce6f4d0c18a2d905af98d10ee0094e894
COPY --from=charmap /usr/local/bin/charmap /usr/local/bin/charmap
```

and have the plugin fill the tokens, then render. `set -e` matters: without it the renderer would carry on and emit the unreplaced tokens.

```yaml
apiVersion: argoproj.io/v1alpha1
kind: ConfigManagementPlugin
metadata:
  name: lovely-charmap
spec:
  version: v1.0
  generate:
    command: [bash, -c]
    args:
      - |
        set -euo pipefail
        # Applications must not configure the pipeline.
        while IFS= read -r name; do unset "$name"; done < <(compgen -e | grep '^ARGOCD_ENV_' || true)
        : "${GROUP:?}" "${CLUSTER_NAME:?}"
        charmap render --env GROUP --env CLUSTER_NAME
        exec argocd-lovely-plugin
```

Manifests carry tokens anywhere in a file, including inside URLs and configuration files:

```yaml
env:
  - name: PUBLIC_URL
    value: "https://ingress.<::REGION::>.example.com/healthz"
```

The values can come from three places:

- **A ConfigMap or Secret in the cluster**, every key, through `envFrom` with a prefix on the sidecar, read with `--env-prefix`. Adding a value is adding a key; a changed value takes effect when the repo-server restarts.
- **The sidecar's own environment**, named one by one with `--env`, with the same restart.
- **The Application spec**, which an ApplicationSet can fill from the cluster's registration Secret. Argo CD passes these as `ARGOCD_ENV_*`, so charmap reads them with `--env-prefix` before the plugin clears them. Argo CD's render cache keys on the spec, so a changed value re-renders with no restart. [argo-fleet]({{< relref "argo-fleet" >}}) works this way, with External Secrets keeping each cluster's values current from a secret store.

Outside Argo CD it is a plain CLI. Given `manifests/configmap.yaml`:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: fleet-identity
data:
  group: "<::GROUP::>"
  cluster: <::CLUSTER_NAME::>
```

a value nobody named is an error, and nothing is written:

```console
$ CLUSTER_NAME=edge-0412 charmap render --dir manifests \
    --set GROUP=us-east
manifests/configmap.yaml:7:12: no value for CLUSTER_NAME
$ echo $?
1
```

Name it, and every file renders:

```console
$ CLUSTER_NAME=edge-0412 charmap render --dir manifests \
    --set GROUP=us-east --env CLUSTER_NAME
$ tail -2 manifests/configmap.yaml
  group: "us-east"
  cluster: edge-0412
```

`check` validates without writing, and `filter` reads stdin and writes stdout. It installs with `go install github.com/ashtonian/charmap/v2@latest` or runs from the `docker.io/ashtonian/charmap` image.

## Good at

- Fleets where each cluster's values live in the cluster: one repository, any number of clusters, and no Git change to add either.
- Pipelines where a missing or malformed value must stop the render rather than ship.
- Safe writes. Changed files are replaced by atomic rename with their permissions and owner kept; unchanged files, symlinks and anything outside `--dir` are never touched.
- Secrets in values. Values never appear in output, logs or errors.
- Running in a cluster. The image is distroless and nonroot, with SBOM and provenance attestations.

## Not for

- Structured data. Values are inserted byte for byte with no YAML or JSON escaping; lists, maps and quoted values belong in Helm values or Kustomize replacements.
- Lenient substitution where a missing variable should become empty; that is `envsubst`'s job.
- Files that use `{{ }}`-style templates under the same delimiters.
