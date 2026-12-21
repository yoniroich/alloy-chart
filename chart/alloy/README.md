# Grafana Alloy Helm chart

A feature-driven chart for [Grafana Alloy](https://grafana.com/docs/alloy/latest/).
You switch on predefined capabilities with booleans and give the destination URL.
The chart builds the Alloy pipelines, least-privilege RBAC, Secrets, mounts,
ports and destinations for you.

> Status: release candidate `0.2.0-rc.1` for integration testing. Image tags
> are development defaults pending organizational approval (see
> [IMAGES.md](IMAGES.md)). Runtime behavior has not yet been verified on a
> cluster; see [docs/testing.md](docs/testing.md) for what is verified
> statically and with local Alloy runs. Start with
> [docs/integration-checklist.md](docs/integration-checklist.md).

## Quick start

Metrics only (Alloy self-monitoring + Pods and Services annotated with
`prometheus.io/scrape: "true"` in the release namespace, with namespace/pod/node/app
labels, written to Mimir):

```yaml
metrics:
  enabled: true
mimir:
  url: https://mimir.example.com/api/v1/push
```

Logs only (Pod logs of the release namespace through the Kubernetes API, with
namespace/pod/container/node/app/service_name/level labels, empty lines dropped):

```yaml
logs:
  enabled: true
loki:
  url: https://loki.example.com/loki/api/v1/push
```

Traces only (OTLP gRPC `4317` and HTTP `4318` to Tempo, no Kubernetes API access):

```yaml
traces:
  enabled: true
tempo:
  endpoint: tempo.example.com:4317
```

```bash
helm install alloy ./alloy -n observability -f my-values.yaml
```

> The chart declares the approved kube-state-metrics chart as an optional
> dependency. Helm requires that package to be present in `charts/` before it
> renders the chart, even when `kubeStateMetrics.enabled=false`. See
> [docs/dependency-management.md](docs/dependency-management.md).

## What you can switch on

| Value | What the chart builds |
|---|---|
| `metrics.enabled` | Mimir remote write, self-monitoring, annotated Pod and Service discovery (deduplicated) |
| `metrics.podDiscovery` / `serviceMonitor` / `podMonitor` | Extra discovery methods |
| `metrics.kubelet` / `metrics.cadvisor` | Node metrics through the kubelet (cluster scope only) |
| `kubeStateMetrics.enabled` | Deploys the approved kube-state-metrics chart and scrapes it |
| `metrics.blackbox` | HTTP/HTTPS/TCP/DNS probes with the embedded blackbox exporter |
| `metrics.staticTargets` / `metrics.nodeExporter` | Fixed scrape targets |
| `metrics.otlp` / `logs.otlp` / `traces.enabled` | One shared OTLP receiver, routed to Mimir / Loki / Tempo |
| `logs.enabled` | Loki write + Pod logs (API by default, or node files) |
| `logs.events` / `journal` / `files` / `syslog` | Additional log sources |
| `host.enabled` | Node metrics with the embedded unix exporter (DaemonSet) |
| `controller.singleNode` | One DaemonSet Pod on a single-node cluster collects everything ([docs/single-node.md](docs/single-node.md)) |
| `clustering.enabled` | Distributes scraping and API log tailing across replicas |
| `persistence.enabled` | Persistent storage for the WAL and positions |

Every value is documented inline in [values.yaml](values.yaml) and validated by
[values.schema.json](values.schema.json). Copy-paste examples are in
[examples/](examples/).

## Documentation

The `docs/` directory is kept in the repository and is not part of the packaged
chart (`.helmignore`); `examples/` is packaged.

| Topic | Document |
|---|---|
| How the chart works, generated configuration | [docs/architecture.md](docs/architecture.md) |
| Integration checklist for the internal environment | [docs/integration-checklist.md](docs/integration-checklist.md) |
| Feature, controller and version compatibility | [docs/compatibility.md](docs/compatibility.md) |
| Single-node clusters (k3s) | [docs/single-node.md](docs/single-node.md) |
| OTLP pipeline, namespace attributes, Tempo | [docs/otlp-and-tempo.md](docs/otlp-and-tempo.md) |
| RBAC permission matrix and namespace-scoped monitoring | [docs/rbac.md](docs/rbac.md) |
| TLS, credentials and Secret management | [docs/tls-and-secrets.md](docs/tls-and-secrets.md) |
| kube-state-metrics dependency | [docs/dependency-management.md](docs/dependency-management.md) |
| Air-gapped installation | [docs/air-gapped.md](docs/air-gapped.md) |
| OpenShift | [docs/openshift.md](docs/openshift.md) |
| Clustering, persistence, reliability | [docs/clustering-and-persistence.md](docs/clustering-and-persistence.md) |
| Self-monitoring and PromQL examples | [docs/self-monitoring.md](docs/self-monitoring.md) |
| Upgrade and rollback | [docs/upgrade-and-rollback.md](docs/upgrade-and-rollback.md) |
| Troubleshooting | [docs/troubleshooting.md](docs/troubleshooting.md) |
| Adding a new capability | [docs/adding-capabilities.md](docs/adding-capabilities.md) |
| Tests and integration test plan | [docs/testing.md](docs/testing.md) |

## Examples

| Scenario | File |
|---|---|
| Metrics only / logs only / traces only | `metrics-only.yaml`, `logs-only.yaml`, `traces-only.yaml` |
| Combined telemetry | `combined-telemetry.yaml` |
| Namespace monitoring (recommended, incl. Events, optional kube-state-metrics) | `namespace-monitoring.yaml` |
| Multi-namespace / cluster-wide | `multi-namespace.yaml`, `cluster-monitoring.yaml` |
| Single-node cluster | `single-node-monitoring.yaml` |
| Air-gapped | `air-gapped.yaml` |
| Existing / generated Secrets | `existing-secrets.yaml`, `generated-secrets.yaml` |
| Shared CA + mutual TLS | `mutual-tls.yaml` |
| Existing / bundled kube-state-metrics | `existing-kube-state-metrics.yaml`, `bundled-kube-state-metrics.yaml` |
| Full advanced monitoring | `full-monitoring.yaml` |
| Others | `events-only`, `daemonset`, `host-monitoring`, `blackbox-monitoring`, `clustering`, `statefulset`, `openshift`, `existing-rbac` |

## Advanced customization

`extraConfig` (raw Alloy, appended), `extraObjects`, `extraSecrets`,
`extraSecretMounts`, `rbac.extraRules`, `env`, `extraVolumes`, `extraContainers`
and `extraPorts` are escape hatches. Standard scenarios never need them. RBAC is
generated only for chart-managed features: custom Alloy components need explicit
`rbac.extraRules`. These values are trusted input: anyone who can set them can
run arbitrary containers or grant permissions in the release namespace.
