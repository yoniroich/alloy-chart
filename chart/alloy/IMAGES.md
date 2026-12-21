# Image inventory

The chart uses at most two runtime images. No sidecars, reloaders, validators,
shell init containers or exporters are added: the blackbox and unix exporters
are built into Alloy, and configuration validation reuses the Alloy image.

| Image | Original registry | Repository | Tag | Digest | Purpose | Required | Features | Reuse existing approved image | Needs approval |
|---|---|---|---|---|---|---|---|---|---|
| Grafana Alloy | `docker.io` | `grafana/alloy` | `v1.22.0` (chart `appVersion`, development default) | not pinned: not verified from this environment | Alloy agent and `config-validation` init container | Yes | All | Yes, if the approved image is v1.9.0 or newer (`alloy validate`) | Yes, pending: the approved tag/digest replaces the default |
| kube-state-metrics | Defined by the approved dependency chart | Defined by the approved dependency chart | Defined by the approved dependency chart | Defined by the approved dependency chart | Kubernetes object state metrics | No (`kubeStateMetrics.enabled`) | kube-state-metrics scraping | Yes: owned by the approved chart | Managed with the dependency |

Architectures: the upstream Alloy release publishes multi-arch images
(linux/amd64, linux/arm64 and others). Not verified from this environment;
check the approved mirror with `crane manifest` or `skopeo inspect`.

## Configuring the image

```yaml
global:
  imageRegistry: registry.example.local/mirror   # used when image.registry is empty
  imagePullSecrets:
    - name: example-registry
image:
  registry: ""                 # may contain path segments
  repository: grafana/alloy
  tag: v1.22.0                 # never "latest" (rejected by the schema)
  digest: sha256:<digest>      # optional, appended as @sha256:...
```

`image.registry` defaults to `docker.io` and wins over `global.imageRegistry`;
set `image.registry: ""` to use the global value (see
[docs/air-gapped.md](docs/air-gapped.md#image-registry-precedence)).
Single-node mode, Service discovery and all other 0.2.0 features add no image.

## Offline import (development default)

```bash
# On a connected host
skopeo copy docker://docker.io/grafana/alloy:v1.22.0 docker-archive:alloy-v1.22.0.tar
# In the air-gapped environment
skopeo copy docker-archive:alloy-v1.22.0.tar docker://registry.example.local/mirror/grafana/alloy:v1.22.0
```

## Verification

`tests/run_tests.py` renders every example and scenario and fails if any
workload in the rendered manifests (including dependency charts) uses an image
other than the single Alloy image. With the approved kube-state-metrics chart
in place, run `helm template` and list images to confirm that the dependency
adds only its own image (no kube-rbac-proxy or hook images):

```bash
helm template x ./alloy --set metrics.enabled=true --set kubeStateMetrics.enabled=true \
  --set mimir.url=https://mimir.example.com/api/v1/push | grep -E '^\s+image:' | sort -u
```
