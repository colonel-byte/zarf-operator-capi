# `capi-operator`

This package deploys the [Cluster API Operator](https://cluster-api-operator.sigs.k8s.io) and, as a separate opt-in component, the core Cluster API provider it then manages - the first two pieces of an air-gapped CAPI management cluster. It tracks two upstreams: the operator's Helm chart ([kubernetes-sigs/cluster-api-operator](https://github.com/kubernetes-sigs/cluster-api-operator)), which the package version follows, and the core [cluster-api](https://github.com/kubernetes-sigs/cluster-api) release pinned in `x-capi.version`. Bootstrap, control-plane, and infrastructure providers ship in their own packages (cargoship, incus) and are declared to the operator the same way the core provider is here.

## Build

```sh
zarf package create --confirm . --flavor upstream
```

Published automatically on every push to `main` as `oci://ghcr.io/colonel-byte/zarf/capi-operator`, signed with the org cosign key. A `v*` tag publishes an additional stable tag.

## Deploy

```sh
zarf package deploy oci://ghcr.io/colonel-byte/zarf/capi-operator \
  --key https://raw.githubusercontent.com/colonel-byte/.github/refs/heads/main/cosign.pub \
  --confirm
```

Deploying with `--confirm` alone installs nothing - every component is optional, so name them: `--components capi-operator-images,capi-operator-chart,capi-core-provider`.

## What it needs off the cluster

Nothing at deploy time. Building the package needs GitHub reachable: the chart pull, and `.github/hack/core-provider.sh` downloading the pinned core release's `core-components.yaml` and `metadata.yaml`.

## Check before you deploy

cert-manager must already be on the cluster - the operator's webhook gets its certificate from it, and the chart's bundled copy is disabled in `values/base.yml`:

```sh
kubectl get pods -n cert-manager
```

## Gotchas

- The `capi-core-provider` component is a `CoreProvider` CR plus a ConfigMap carrying the core components gzipped (they are over the 1 MiB ConfigMap limit raw), annotated `provider.cluster.x-k8s.io/compressed: "true"`. The operator matches the ConfigMap to the CR by name, which is the version - so `x-capi.version`, the CR's `spec.version`, and the controller image pin in `x-artifacts.images` move together, each under its own renovate comment.
- The operator chart and the core release version independently; the operator's supported CAPI range has to include the pinned release when either moves.
- `zarf dev find-images` cannot see the core controller image inside the gzipped ConfigMap, which is why it is folded in from `x-artifacts.images` by `.github/hack/zarf.sh`.

## Layout

| Path                             | What lives there                                                              |
| -------------------------------- | ----------------------------------------------------------------------------- |
| `zarf.yaml`                      | The package: metadata, images, chart, and core-provider components            |
| `common/zarf.yaml`               | The operator chart, as an importable `ZarfComponentConfig`                    |
| `values/`                        | Helm values: `base.yml` shared, one file per flavor                           |
| `manifest/core-provider.yaml`    | The `CoreProvider` CR the core-provider component applies                     |
| `.github/hack/core-provider.sh`  | Builds the core components ConfigMap into `.direnv/` at create                |
| `.github/hack/zarf.sh`           | Regenerates the images list from `zarf dev find-images` on renovate PRs       |
