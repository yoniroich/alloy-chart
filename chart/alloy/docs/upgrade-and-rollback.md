# Upgrade and rollback

## Upgrade

```bash
helm diff upgrade alloy ./alloy -n observability -f values.yaml   # if the helm-diff plugin is available
helm upgrade alloy ./alloy -n observability -f values.yaml
kubectl -n observability rollout status deploy/alloy               # or ds/ / sts/
```

* Config or chart-managed Secret changes roll the Pods (checksum annotations).
* The `config-validation` init container stops a rollout with an invalid
  configuration before the running Pods are replaced.
* Changing `controller.type` replaces the workload (one controller is deleted,
  another created): expect a short gap.
* Changing the Alloy image: check the Alloy release notes and run
  `tests/run_tests.py` with the new `alloy` binary first.
* Changing `rbac.scope` adds/removes Roles in other namespaces; the installer
  needs rights there.

## Rollback

```bash
helm history alloy -n observability
helm rollback alloy <revision> -n observability
```

Rollback restores manifests and chart-managed Secrets of that revision.
Existing (external) Secrets and PVC contents are not rolled back.

## Changes in 0.2.0-rc.1 (from 0.1.0)

Behavior changes (no value was renamed or removed):

| Change | Effect | Keep the old behavior |
|---|---|---|
| `metrics.serviceDiscovery.enabled` defaults to `true` | Endpoints of Services annotated `prometheus.io/scrape: "true"` are scraped; Role gains services and endpointslices list/watch | `metrics.serviceDiscovery.enabled: false` |
| Service targets no longer carry a `service` label | Several Services selecting one Pod give one target instead of duplicates | not configurable (use ServiceMonitor for per-Service labels) |
| Service discovery ignores not-ready endpoints and Pod ports outside the Service | fewer failed scrapes | - |
| Pod annotation discovery skips containers without ports when `prometheus.io/port` is missing | no more scrapes of `<pod IP>:80` | set `prometheus.io/port` |
| `app` label also from `app` / `k8s-app` labels; added to Service and label-selected Pod targets | more targets carry `app` | `enrichment.app: false` |
| Loki labels `app` and `service_name` added to Pod logs | new labels (bounded) | `enrichment.app` / `enrichment.serviceName: false` |
| Log `level` label limited to a fixed set (`warning` -> `warn`) | unknown JSON levels no longer become labels | - |
| k8sattributes Role no longer includes ReplicaSets | fewer permissions | add via `rbac.extraRules` for older Alloy versions |
| DaemonSet: Service discovery allowed (node-local) | previously rejected | - |

New values: `controller.singleNode`, `enrichment.app`, `enrichment.serviceName`,
`traces.namespace.aliases`. Fixed: trace-only OTLP processors were rendered
(unconnected) when only `metrics.otlp`/`logs.otlp` were enabled.
