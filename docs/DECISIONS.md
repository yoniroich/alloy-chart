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
