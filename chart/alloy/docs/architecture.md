# Architecture

## Design in one sentence

`values.yaml` is read once by `alloy.features` (`templates/_features.tpl`); the
resolved result drives the Alloy configuration, RBAC, token mounting, volumes,
ports and validation, so they cannot drift apart.

```mermaid
flowchart LR
  V[values.yaml] --> F[alloy.features<br/>resolved capabilities,<br/>namespaces, destinations]
  F --> C[configmap.yaml<br/>config.alloy from fragments]
  F --> R[_rbac.tpl<br/>catalog -> merged rules]
  F --> P[_pod.tpl<br/>volumes, mounts, env, ports]
  F --> X[_validation.tpl<br/>fail with values path]
  V --> T[alloy.destinationTls<br/>CA / client cert / auth model]
  T --> P
  T --> C
  T --> S[secrets.yaml]
```

## Templates

| File | Responsibility |
|---|---|
| `_helpers.tpl` | Names, labels, image reference, Alloy quoting helpers, kube-state-metrics Service name |
| `_features.tpl` | The single feature-resolution helper and namespace blocks |
| `_tls.tpl` | Per-destination TLS/credential model and inbound OTLP TLS model |
| `_rbac.tpl` | Capability -> permission catalog and rule merging |
| `_pod.tpl` | Shared PodSpec for all controllers |
| `_alloy.tpl` | Small helpers used by fragments (headers, labels, OTLP wiring) |
| `_validation.tpl` | Static validation with actionable messages |
| `controller.yaml` | Exactly one Deployment, DaemonSet or StatefulSet |
| `configmap.yaml` | Assembles `config.alloy` |

## Generated configuration

`configmap.yaml` concatenates chart-owned fragments from `config/` in a fixed
order. A fragment is included only when its capability is active. Each fragment
is a trusted chart file rendered with `tpl`; user values are inserted only
through quoting helpers (`toJson` produces valid Alloy string literals).
`extraConfig` is appended verbatim and never templated.

Every source forwards to one hub per signal, so users never write `forward_to`:

```mermaid
flowchart LR
  subgraph Metrics
    SM[self-monitoring] & AD[annotated Pods] & SD[annotated Services] & KL[kubelet/cAdvisor] & KSM[kube-state-metrics] & BB[blackbox] & ST[static targets] & UX[unix exporter] --> MH[prometheus.relabel.metrics_common]
    MH --> MW[prometheus.remote_write.mimir]
  end
  subgraph Logs
    PL[Pod logs API/files] & EV[Events] & JN[journal] & FL[files] & SY[syslog] --> LH[loki.process.logs_common]
    LH --> LW[loki.write.loki]
  end
  subgraph OTLP
    RX[otelcol.receiver.otlp] --> ML[memory_limiter] --> K8[k8sattributes] --> RS[resource transform]
    RS -->|traces| FI[filter] --> TS[span transform] --> SA[sampling] --> BA[batch]
    RS -->|metrics, logs| BA
    BA -->|traces| TE[Tempo exporter]
    BA -->|metrics| EP[otelcol.exporter.prometheus] --> MH
    BA -->|logs| EL[otelcol.exporter.loki] --> LH
  end
```

Optional stages are skipped and the wiring adjusts (`alloy.otlpOutput`).

| Fragment | Alloy components |
|---|---|
| `core/logging.alloy` | `logging` |
| `core/kubernetes.alloy` | `discovery.kubernetes "pods"` (namespaces + node filter) |
| `metrics/mimir.alloy` | `prometheus.relabel "metrics_common"`, `prometheus.remote_write "mimir"` |
| `metrics/self-monitoring.alloy` | `prometheus.exporter.self`, scrape |
| `metrics/annotation-discovery.alloy` | relabel + scrape of annotated Pods |
| `metrics/pod-discovery.alloy` | label-selected Pods |
| `metrics/service-discovery.alloy` | `endpointslice` role, annotated Services |
| `metrics/monitors.alloy` | `prometheus.operator.servicemonitors/podmonitors` |
| `metrics/kubelet.alloy` | node discovery, kubelet and cAdvisor scrapes |
| `metrics/kube-state-metrics.alloy` | static scrape of the dependency Service |
| `metrics/static-targets.alloy` | static targets, existing node exporters |
| `metrics/blackbox.alloy` | `prometheus.exporter.blackbox` |
| `host/unix-exporter.alloy` | `prometheus.exporter.unix` |
| `logs/loki.alloy` | `loki.process "logs_common"`, `loki.write "loki"` |
| `logs/pods-api.alloy` / `pods-files.alloy` | API tailing or file tailing |
| `logs/events.alloy`, `journal.alloy`, `files.alloy`, `syslog.alloy` | other log sources |
| `otlp/pipeline.alloy` | receiver, processors, exporters |

To see the result: `helm template x ./alloy -f values.yaml | yq 'select(.kind=="ConfigMap") | .data["config.alloy"]'`.

## Helm rendering time vs Alloy runtime

Values known when Helm renders (cluster name, URLs, namespaces) are written as
Alloy literals. Values only known at runtime are Alloy expressions:
`sys.env("POD_NAME")`, `sys.env("NODE_NAME")` (Downward API) and credentials
`sys.env("MIMIR_AUTH_PASSWORD")` (secretKeyRef). Credentials never appear in the ConfigMap.

## Reload

`checksum/config` and `checksum/secrets` Pod annotations change when the
generated config or chart-managed Secrets change, so Helm upgrades roll the
Pods. No reloader sidecar is used. Changes to existing (external) Secrets do not
change the checksum: restart the Pods after rotating them.

## Metrics discovery and duplicate targets

`metrics.enabled: true` turns on self-monitoring, Pod annotation discovery and
Service annotation discovery (all in the watched namespaces only). Nothing is
scraped without an explicit `prometheus.io/scrape: "true"` annotation (or an
explicit `podDiscovery.labelSelector`, static target or monitor resource).

| Situation | Behavior |
|---|---|
| Pod annotated and also behind an annotated Service | scraped once, by Pod discovery (`job="kubernetes-pods"`) |
| Several annotated Services select the same Pod | one target: Service targets carry no per-Service label, identical targets are deduplicated by `prometheus.scrape` |
| Pod with several container ports + `prometheus.io/port` | one target on that port |
| Pod with several container ports, no `prometheus.io/port` | every declared port is scraped; containers without ports are skipped. Set `prometheus.io/port` |
| Service with several ports, no `prometheus.io/port` | every Service port is scraped; Pod ports outside the Service are ignored |
| Endpoint not ready | skipped |
| Pod selected by `podDiscovery` and annotated | scraped by annotation discovery only |
| Bundled kube-state-metrics Service/Pods annotated | skipped by annotation discovery; scraped by the `kube_state_metrics` component |
| Multi-node DaemonSet | Pods are node-filtered (field selector), Service endpoints are filtered to the Pod's node |
| ServiceMonitor/PodMonitor selecting annotated workloads | **not** deduplicated: avoid annotating workloads that also have a monitor |

The deduplication of identical targets is Prometheus scrape-pool behavior. It
was verified with a real Alloy v1.22.0 process on chart-generated relabel rules
(`tests/run_tests.py`, "runtime: Service discovery dedup"), not on a cluster.

Labels on discovered targets: `job`, `namespace`, `pod`, `node`, `app`
(`app.kubernetes.io/name` -> `app` -> `k8s-app`), plus `container` for
label-selected Pods; `cluster`/`environment` as external labels.

## Logs: labels and processing

Pod log labels: `namespace`, `pod`, `container`, `node`, `job`
(`<namespace>/<container>`), `app`, `service_name`, `level` (when detected), and
`cluster`/`environment` as external labels. `service_name` comes from the
annotation `resource.opentelemetry.io/service.name`, then
`app.kubernetes.io/name`, `app`, `k8s-app`, then the container name. Arbitrary
Kubernetes labels and annotations are never turned into Loki labels.

Default processing in `loki.process "logs_common"` (shared by every log source):

1. level detection: `level=`/`lvl=`/`severity=` (key=value or JSON) with a
   fixed set of values, normalized to `trace|debug|info|warn|error|fatal|critical`.
   Any other value (for example `"level":"Information"`) produces no label;
2. empty and whitespace-only lines are dropped.

Nothing else is filtered by default. Optional stages: JSON extraction,
multiline, debug dropping, masking (regex-based, best effort: it does not
guarantee that all sensitive data is removed), trace correlation (`trace_id`
as structured metadata, never as a label; needs Loki 3 with structured
metadata enabled).
