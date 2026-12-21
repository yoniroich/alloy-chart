# OTLP pipeline, namespaces and Tempo

## Default pipeline (`traces.enabled: true`)

```
otelcol.receiver.otlp (gRPC 4317, HTTP 4318)
  -> memory_limiter (80 % / 20 % of the container memory limit)
  -> [k8sattributes]            traces.kubernetesAttributes.enabled (off)
  -> [resource transform]       only when something is configured to be set
  -> [filter]                   traces.filtering.enabled (off)
  -> span transform             removes http.request.header.authorization / cookie
  -> [sampling | tail sampling] (off)
  -> batch
  -> otelcol.exporter.otlp(http) "tempo"  retry_on_failure + sending_queue, TLS, tenant
```

`metrics.otlp.enabled` and `logs.otlp.enabled` reuse the same receiver and the
shared stages (memory limiter, k8sattributes, resource transform, batch), then
go to the Mimir and Loki hubs. Trace-only stages are never rendered for them.
Basic OTLP reception needs no Kubernetes API access and no RBAC.

## Namespace attributes

Incoming resource attributes are preserved. The resource transform only sets
an attribute `where attributes[...] == nil`.

| `traces.namespace.mode` | Effect on `k8s.namespace.name` | API access |
|---|---|---|
| `passthrough` (default) | untouched | none |
| `release` | set to the release namespace where missing | none |
| `static` | set to `traces.namespace.value` where missing | none |
| `kubernetes` | from k8sattributes (Pod lookup by IP/UID/connection) | pods get/list/watch |
| `disabled` | removed | none |

`traces.namespace.*` applies to **every OTLP signal** (traces, `metrics.otlp`,
`logs.otlp`), because the resource transform is shared. The name is kept for
compatibility.

`traces.namespace.aliases` (default `[]`) optionally copies
`k8s.namespace.name` into additional resource attributes where they are
missing, for example:

```yaml
traces:
  namespace:
    mode: release
    aliases: ["service.namespace"]   # or ["namespace"]
```

No alias is added by default: the chart does not duplicate namespace
information or change the attribute naming contract.

k8sattributes: the Alloy reference does not state whether the processor keeps
an attribute that already exists on incoming data. Verify in the integration
environment before enabling `mode: kubernetes` for workloads that already send
`k8s.namespace.name`.

## Attributes relevant for Tempo

| Attribute | Typical producer | Chart behavior |
|---|---|---|
| `service.name` | application SDK | untouched |
| `service.namespace` | application SDK | untouched; optional alias target |
| `k8s.namespace.name` | SDK / OTel Operator / k8sattributes / this chart (`release`, `static`) | set only where missing |
| `namespace` | some SDKs or legacy setups | untouched; optional alias target |
| `k8s.pod.name`, `k8s.node.name` | SDK / k8sattributes | untouched unless k8sattributes is enabled |

## Three different things

1. **Resource attributes produced by Alloy**: what this chart controls (table
   above). They are stored on the spans in Tempo.
2. **Dimensions configured in Tempo Metrics Generator**: Tempo's own
   configuration (`metrics_generator.processor.span_metrics.dimensions`,
   `service_graphs.dimensions`, per-tenant overrides). Tempo does not require a
   specific namespace attribute; it uses whatever attribute names are listed
   there. This chart does not configure Tempo.
3. **Labels on span metrics and service graph series**: produced by Tempo from
   those dimensions. `service.name` becomes `service`; other attribute names are
   converted to Prometheus label names (for example `k8s.namespace.name` ->
   `k8s_namespace_name`). The exact mapping depends on the Tempo version and its
   settings; check the series in Mimir.

To get a namespace label on service graphs, list the attribute that your spans
actually carry (usually `k8s.namespace.name`) in the Tempo dimensions. Use
`aliases` only if Tempo or dashboards already expect another name.
