# Air-gapped installation

1. Mirror the Alloy image (see [IMAGES.md](../IMAGES.md)) and the approved
   kube-state-metrics image (if used).
2. Vendor the approved kube-state-metrics chart into `charts/` and commit
   `Chart.lock` (see [dependency-management.md](dependency-management.md)).
3. Package once: `helm package chart/alloy` produces a self-contained `.tgz`.
4. Install from the package with values like `examples/air-gapped.yaml`:

```yaml
global:
  imageRegistry: registry.example.local/mirror
  imagePullSecrets: [{name: example-registry}]
  tls:
    caConfigMap: {name: internal-ca}
  proxy:
    httpsProxy: http://proxy.example.local:3128
    noProxy: .svc,.cluster.local,10.0.0.0/8
image:
  registry: ""          # use global.imageRegistry
```

## Image registry precedence

`image.registry` defaults to `docker.io` and **wins** over
`global.imageRegistry`. This is intentional: a per-image setting always beats
the global one. To use the global registry, set `image.registry: ""`:

| `image.registry` | `global.imageRegistry` | Result |
|---|---|---|
| `docker.io` (default) | empty | `docker.io/grafana/alloy:<tag>` |
| `docker.io` (default) | `registry.local/mirror` | `docker.io/grafana/alloy:<tag>` (global ignored) |
| `""` | `registry.local/mirror` | `registry.local/mirror/grafana/alloy:<tag>` |
| `registry.local/other` | anything | `registry.local/other/grafana/alloy:<tag>` |

Both values may contain path segments. `image.digest` is appended as
`@sha256:...`. The `config-validation` init container always uses the same
reference. The kube-state-metrics image is configured in the approved
dependency chart (`kubeStateMetrics.image...` per that chart's values).

## External dependencies

Standard pipelines need no internet access: no downloads, no remote
configuration, no usage reporting. Network connections are only made to the
configured Mimir/Loki/Tempo endpoints, the Kubernetes API (when a feature
needs it), scraped targets inside the cluster, kubelets (if enabled) and the
targets you configure for blackbox probes. Remaining items you supply:
the Alloy image, the kube-state-metrics package and image, the CA and client
certificates, and credentials.

What the chart guarantees:

* no runtime downloads, no remote configuration, no public endpoints by default
* anonymous usage reporting disabled (`--disable-reporting`)
* no Helm `lookup`, so `helm template` and GitOps render offline
* rendering the packaged chart was tested with the network disabled
  (`tests/run_tests.py`, "offline packaging")

Proxy variables are only used by destination clients
(`proxy_from_environment = true`); scrapes inside the cluster are not proxied
as long as `noProxy` covers cluster addresses.
