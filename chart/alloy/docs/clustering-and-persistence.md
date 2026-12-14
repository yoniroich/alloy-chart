# Clustering, persistence and reliability

## Clustering

```yaml
controller:
  replicas: 3
clustering:
  enabled: true
```

The chart then sets the process flags (`--cluster.enabled`, `--cluster.join-addresses`
pointing at the headless `<fullname>-cluster` Service, `--cluster.advertise-address`)
**and** adds `clustering { enabled = true }` to the components that support
it: `prometheus.scrape` (except self-monitoring), `prometheus.operator.*` and
`loki.source.kubernetes`. Targets are then shared between replicas instead of
being collected by every replica.

Not distributed by clustering:

| Component | Behavior | Chart rule |
|---|---|---|
| `loki.source.kubernetes_events` | every instance reads all events | Events only with one replica |
| `otelcol.processor.tail_sampling` | needs all spans of a trace on one instance | Tail sampling only with one replica |
| OTLP receiver | load-balanced by the Service | fine for stateless processing |
| Self-monitoring | each replica reports itself | intentional |

More replicas without clustering would duplicate scraping and log tailing,
so `replicas > 1` without `clustering.enabled` fails when such features are on.
DaemonSets cannot use clustering (each node already collects its own data).
Use `podDisruptionBudget.enabled` for rolling updates.

## Persistence

The Alloy storage path (`--storage.path`, default `/var/lib/alloy/data`) holds
the Prometheus remote-write WAL, file tail positions and similar state.

| Controller | `persistence.enabled=true` |
|---|---|
| Deployment | One PVC (or `existingClaim`), one replica only |
| StatefulSet | `volumeClaimTemplates` (one PVC per replica) |
| DaemonSet | `persistence.hostPath` (explicit node directory) |

Without persistence the storage path is an `emptyDir`: it survives container
restarts but not Pod deletion.

## What happens during outages

| Pipeline | Destination outage | Pod restart |
|---|---|---|
| Metrics (remote write) | Samples buffered in the WAL and retried; oldest data dropped when the WAL is truncated (~2h) | WAL replayed only if storage is persistent |
| Logs via API | `loki.write` retries in memory; entries dropped after retries | Tailing resumes from the API; a short gap or duplicates are possible |
| Logs from files | Positions stored in storage path; retries in memory | Resumes from positions if storage persists |
| OTLP traces/metrics/logs | In-memory sending queue + retries | Queued data is lost (no persistent queue) |

The chart does not claim durability beyond this.
