# Decisions

## Approved: Shared outbound CA with per-destination override

Mimir, Loki and Tempo use a shared internal CA. Resolve trust as destination override, then shared CA Secret, then system trust if no custom CA is configured. Keep server verification enabled by default. Each destination supports its own client certificate and private key; do not inherit client credentials from other destinations. The private key stays local. Keep internal endpoints and credentials out of the generic chart.

## Approved constraints

Namespace-scoped permissions by default; explicit opt-in for cluster-wide permissions. Support existing and chart-managed Secrets per the brief; prefer existing Secret references in production. Support private registries and offline use with at most two standard runtime images, reusing the approved kube-state-metrics chart. Its exact source and version are not provided here; verify in Phase 1.

## Approved 2026-12-13: Phase 1 architecture

Feature-resolution helper, fragment-based `config.alloy` with one hub per signal, capability -> permission RBAC catalog, per-destination TLS model with projected volumes, offline-vendored dependency.

## Approved 2026-12-13: kube-state-metrics is an independently managed dependency

The platform team supplies the approved chart (package, version, local repository path) and owns its configuration, image and RBAC. This chart only declares the optional dependency (`alias: kubeStateMetrics`, `condition: kubeStateMetrics.enabled`, placeholder version `0.0.0` and `file://../kube-state-metrics`), exposes the single boolean, and scrapes the Service at `<release>-kube-state-metrics.<namespace>.svc:8080`. No RBAC/namespace synchronization or validation of the dependency's internals; no second flag under `metrics`. Tests use an isolated fixture; no fake dependency is shipped. The operator deploying the dependency is responsible for a compatible namespace scope.

## Approved 2026-12-13: Development defaults

Proceed without organizational Alloy reference configurations (official documentation and best practices). Pinned development image default `grafana/alloy:v1.22.0`, documented as pending approval. No additional runtime images.

## Implementation decisions (Phases 2-9, 2026-12-13)

* **Single controller template** (`controller.yaml`) with a shared PodSpec instead of three files: guarantees exactly one controller.
* **Non-root UID on Kubernetes**: the official image runs as root by default, so `runAsNonRoot` needs a UID. The chart uses the image's built-in `alloy` user (473) unless `openshift.enabled=true`, where UID/GID/fsGroup are omitted for the restricted SCC.
* **`tls.secret.keys.ca` defaults to `""`** (brief showed `ca.crt`): the CA normally comes from the shared CA, so client Secrets are not expected to contain one. Set it explicitly when they do.
* **`kubeStateMetrics.nameOverride: kube-state-metrics`** is set in `values.yaml`: with the alias, the subchart's chart name would become `kubeStateMetrics`, which is not a valid DNS name for its Service. This is part of the naming contract, not an extra configuration layer.
* **External kube-state-metrics** is scraped through `metrics.staticTargets` instead of a `metrics.kubeStateMetrics` block (per the simplification).
* **Credentials via environment variables** (`secretKeyRef` + `sys.env`): one mechanism for every component (including `otelcol.auth.*`), nothing sensitive in the ConfigMap. Rotation needs a Pod restart (documented).
* **Host network metrics** need `host.hostAccess.hostNetwork=true`: without it the exporter would report the container's interfaces. `host.network` therefore defaults to `false`.
* **Node-local log collection** (`files` mode, journal, custom files) needs `logs.hostAccess.enabled=true` and a DaemonSet; custom paths must be under `logs.hostAccess.rootPath`.
* **Replicas > 1 require clustering** for scraping/API log tailing; Events and tail sampling require a single replica.
* **k8sattributes** is limited to one namespace outside cluster scope (the processor's namespace filter accepts one value).
* **ServiceMonitor/PodMonitor CRD check** uses `.Capabilities.APIVersions` (no lookup); offline rendering passes `--api-versions` or sets `metrics.operatorCrdCheck=false`.
* **Formatting check**: `alloy fmt` must parse the generated file; byte-identical formatting (tabs) is not enforced.

## Release candidate decisions (0.2.0-rc.1, 2026-12-21)

* **Service annotation discovery on by default.** `metrics.enabled` alone now
  covers annotated Pods and annotated Services. Cost: the namespaced Role gains
  `services` and `discovery.k8s.io/endpointslices` list/watch. Disable with
  `metrics.serviceDiscovery.enabled=false`.
* **Duplicate targets are avoided by identical label sets, not by a new
  mechanism.** Service targets no longer carry a `service` label, so several
  Services selecting one Pod produce identical targets that `prometheus.scrape`
  deduplicates (verified with a local Alloy v1.22.0 run). Annotated Pods are
  excluded from Service discovery and label-selected Pod discovery; not-ready
  endpoints, Pod ports outside the Service and containers without ports (when
  no `prometheus.io/port`) are skipped. ServiceMonitor/PodMonitor overlaps are
  documented, not detected.
* **Service discovery on a multi-node DaemonSet is node-local** (relabel
  `keep` on `__meta_kubernetes_endpointslice_endpoint_node_name` =
  `sys.env("NODE_NAME")`) instead of being rejected.
* **`controller.singleNode`** (DaemonSet only, default false) lifts the
  per-node duplicate protections for Events, kube-state-metrics,
  static/blackbox/node-exporter targets, ServiceMonitors and tail sampling.
  It is a statement, not a check (no lookup); NOTES.txt warns and recommends a
  `nodeSelector`. Rejected on Deployments/StatefulSets so replica protections
  stay unchanged. No new RBAC, no new image.
* **Bundled kube-state-metrics is excluded from annotation discovery** and a
  kube-state-metrics static target together with the bundled instance fails
  rendering.
* **Log labels `app` and `service_name`** from standard application labels
  (`app.kubernetes.io/name` -> `app` -> `k8s-app`; `service_name` additionally
  from the OTel annotation `resource.opentelemetry.io/service.name` and the
  container name as last fallback). Switches `enrichment.app` and
  `enrichment.serviceName` follow the existing `enrichment.*` pattern.
* **Bounded `level` label.** Values are normalized to a fixed set; anything
  else removes the key (verified with a local Alloy run). Previously a JSON
  `level` field could create arbitrary label values.
* **Optional namespace aliases for OTLP** (`traces.namespace.aliases`, default
  empty): copy `k8s.namespace.name` into other attributes where missing. No
  default duplication; the existing `traces.namespace` contract is unchanged
  and documented as shared by all OTLP signals.
* **k8sattributes RBAC without ReplicaSets**: the Alloy v1.22 reference states
  the processor no longer watches ReplicaSets.
* **kube-state-metrics duplicate check matches the bundled Service address**
  (name, release namespace, port, any DNS spelling) instead of the substring
  `kube-state-metrics` in job or address, which rejected unrelated instances
  and missed short names, FQDNs and `fullnameOverride` names.
* **Packaging**: `.helmignore` excludes `tests/` and `docs/` (from main);
  `examples/` stays in the package. The offline packaging test asserts both.
* **Chart version 0.2.0-rc.1**: behavior changes are listed in
  `chart/alloy/docs/upgrade-and-rollback.md`; no value was renamed or removed.
