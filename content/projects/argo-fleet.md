---
title: argo-fleet
weight: 20
group: tools
selected: true
stack: Argo CD · Kustomize · Shell · Go (charmap)
aliases: [/work/argo-fleet/, /projects/charmap/]
tagline: Four ways to deliver one Git repository to a Kubernetes fleet, weighed up to 10,000 clusters.
summary: Four ways to run the same applications across a fleet of Kubernetes clusters from one Git repository, weighed for one cluster, a few hundred and ten thousand.
facts:
  - label: Approaches, runnable
    value: "4"
  - label: Fleet sizes weighed
    value: 1 · 100s · 10,000
  - label: Tested on
    value: Argo CD 3.5
repo: https://github.com/ashtonian/argo-fleet
---

## What it solves

Running the same applications on many clusters from one repository forces decisions that look small at one cluster and dominate at ten thousand. How clusters are grouped, how a revision is pinned, how a change is promoted, and how many directories someone has to maintain.

## Use it

Each approach is a directory of ApplicationSets and the applications they generate. In the lovely approach, a cluster joins the fleet through labels and an annotation on its Argo CD cluster Secret, so adding a cluster needs no Git change. Its base ApplicationSet crosses every managed cluster with every base application, at the commit that cluster's annotation pins:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: fleet-base
  namespace: argocd
spec:
  generators:
    - matrix:
        generators:
          - clusters:
              selector:
                matchLabels:
                  fleet.ashtonian.dev/managed: "true"
          - git:
              repoURL: https://github.com/ashtonian/argo-fleet.git
              revision: '{{ index .metadata.annotations "fleet.ashtonian.dev/revision" }}'
              directories:
                - path: lovely/apps/base/*
  template:
    metadata:
      name: "base-{{ .path.basename }}"
    spec:
      source:
        path: "{{ .path.path }}"
      destination:
        namespace: "{{ .path.basename }}"
```

To run it end to end on a kind cluster, as CI does (needs Docker, kind, kubectl, Helm and yq; the script refuses any context not named `kind-*`):

```sh
kind create cluster --name fleet
docker build -t fleet-cmp:dev lovely/cmp && kind load docker-image fleet-cmp:dev --name fleet
scripts/e2e.sh fleet-cmp:dev "$(git ls-remote https://github.com/ashtonian/argo-fleet.git refs/heads/main | cut -f1)"
kind delete cluster --name fleet
```

## Approach

- Four runnable approaches built on ApplicationSets: overlay, matrix, lovely with [charmap](#charmap), and native Kustomize.
- Each is weighed at three fleet sizes, assuming 20 base applications and two addons per cluster.
- CI installs the lovely and native approaches into kind clusters, with External Secrets delivering each cluster's identity, and validates the overlay and matrix manifests against Argo CD's schemas.

## Result

What the comparison shows at 10,000 clusters:

- **Topology.** A central Argo CD would reconcile 220,000 Applications. One per cluster avoids it.
- **Revision pinning.** Tracking a branch costs about 56 Git requests a second, against GitHub's guidance of 15 per repository. Full commit SHAs cost none.
- **Directories to maintain.** Native 31, lovely 30, matrix 30,125, overlay 220,025.

These figures are worked out from the stated assumptions, not measured on a running fleet.

## Good at

- Choosing an approach before a fleet outgrows it, with the costs that only show at scale counted up front.
- Rollouts by ring, each pinned to a commit and promoted with one write.
- Deletion safety. No ApplicationSet deletes an Application, and a missing parameter fails generation instead of rendering an empty string.

## Not for

- Dropping in as is. The example workloads are placeholders, and adopting a pattern means pointing its repository URL and label domain at your own.
- Argo CD versions it hasn't been tested on. CI runs Argo CD 3.5.4 on Kubernetes 1.36; the overlay and matrix approaches are validated against schemas but not installed.
- Secrets as fleet values. Identity values are visible in Application specs and Argo CD's UI.

## charmap

[charmap](https://github.com/ashtonian/charmap) is the tool behind the lovely approach. A fleet runs the same manifests with a few values that differ per cluster: a site number, a region, a cluster name, an endpoint. Those values already live in the cluster, in a ConfigMap or Secret written when it was provisioned or kept current by External Secrets. charmap runs inside Argo CD's config management plugin, ahead of [argocd-lovely-plugin](https://github.com/crumbhole/argocd-lovely-plugin), and fills `<::KEY::>` tokens with the cluster's own values before Kustomize or Helm render, so adding a cluster or a value changes nothing in Git.

Substitution is all or nothing. A value nobody named is an error with its file, line and column, and nothing is written:

```console
$ CLUSTER_NAME=edge-0412 charmap render --dir manifests \
    --set GROUP=us-east
manifests/configmap.yaml:7:12: no value for CLUSTER_NAME
$ echo $?
1
```

In the plugin, `set -e` stops the render there instead of shipping the unreplaced tokens:

```yaml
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

Values come from a ConfigMap or Secret mounted on the sidecar, the sidecar's own environment, or the Application spec, which an ApplicationSet fills from the cluster's registration Secret. Changed files are replaced by atomic rename, values never appear in output or errors, and the image is distroless and nonroot with SBOM and provenance attestations. It inserts values byte for byte, so structured data belongs in Helm values or Kustomize replacements instead. It installs with `go install github.com/ashtonian/charmap/v2@latest` or runs from the `docker.io/ashtonian/charmap` image.
