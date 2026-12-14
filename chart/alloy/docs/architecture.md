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
