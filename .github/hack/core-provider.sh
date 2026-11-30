#!/usr/bin/env bash

set -e
set -u
set -o pipefail

# Builds the ConfigMap the capi-core-provider component ships, from the core Cluster API release
# that zarf.yaml's x-capi.version pins - so the ConfigMap can never carry a version the package
# does not name. core-components.yaml is ~1.2 MiB, over the 1 MiB a ConfigMap holds, so the
# components go in gzipped under binaryData with the operator's compressed annotation; the
# metadata stays plain. The ConfigMap's name is the version, which is how the operator matches
# it to the CoreProvider's spec.version.

version="$(yq '.x-capi.version' zarf.yaml)"
dir=".direnv/manifests"
mkdir -p "$dir"

curl -fsSL -o "$dir/core-components.yaml" \
  "https://github.com/kubernetes-sigs/cluster-api/releases/download/${version}/core-components.yaml"
curl -fsSL -o "$dir/metadata.yaml" \
  "https://github.com/kubernetes-sigs/cluster-api/releases/download/${version}/metadata.yaml"

gzip -9 -c "$dir/core-components.yaml" | base64 -w0 > "$dir/components.b64"

# load_str rather than strenv for the components: the base64 blob is larger than a single
# environment value is allowed to be
version="$version" yq -n "
  .apiVersion = \"v1\" |
  .kind = \"ConfigMap\" |
  .metadata.name = strenv(version) |
  .metadata.namespace = \"capi-system\" |
  .metadata.labels.\"provider-components\" = \"cluster-api\" |
  .metadata.annotations.\"provider.cluster.x-k8s.io/compressed\" = \"true\" |
  .binaryData.components = load_str(\"$dir/components.b64\") |
  .data.metadata = load_str(\"$dir/metadata.yaml\")
" > "$dir/core-provider-configmap.yaml"
