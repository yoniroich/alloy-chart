# kube-state-metrics dependency

kube-state-metrics is an **independently managed** chart owned by the platform
team. This chart only:

1. declares it as an optional dependency (`Chart.yaml`),
2. exposes `kubeStateMetrics.enabled`,
3. scrapes its Service and forwards the metrics to the Mimir pipeline.

The dependency's configuration, image, RBAC and namespace scope are its own
responsibility. This chart does not synchronize or validate them.

## Declaration

```yaml
dependencies:
  - name: kube-state-metrics
    alias: kubeStateMetrics
    version: "0.0.0"                       # TODO: approved version
    repository: "file://../kube-state-metrics"  # TODO: approved local path
    condition: kubeStateMetrics.enabled
```

## Adding the approved package (offline)

```bash
# Place the approved chart next to this chart (repository path above), or
# update repository/version in Chart.yaml to the approved values, then:
cd chart/alloy
helm dependency build        # creates charts/kube-state-metrics-<version>.tgz and Chart.lock
git add Chart.lock charts/kube-state-metrics-<version>.tgz
```

After this, installation and rendering need no network and never run
`helm dependency update`.

> Helm checks dependencies before rendering. Until the package is in
> `charts/`, `helm template`/`install` fail with "found in Chart.yaml, but
> missing in charts/ directory", even with `kubeStateMetrics.enabled=false`.
> The test suite uses an isolated fixture (`tests/fixtures/`), which is never
> packaged or shipped.

## Service address contract

Alloy scrapes `http://<service>.<release namespace>.svc:8080/metrics` where

```
<service> = kubeStateMetrics.fullnameOverride                       if set
          = <release>                                               if the release name contains "kube-state-metrics"
          = <release>-kube-state-metrics                            otherwise
```

This mirrors the upstream prometheus-community chart. Two details matter:

* The alias `kubeStateMetrics` would become the subchart's chart name, which
  is not a valid DNS name. `values.yaml` therefore sets
  `kubeStateMetrics.nameOverride: kube-state-metrics`.
* The port is 8080 (`kubeStateMetrics.service.port` is honored if the
  approved chart uses it).

**Verify** with the approved chart:
`helm template r ./alloy --set metrics.enabled=true,kubeStateMetrics.enabled=true,mimir.url=https://m/api/v1/push | grep -A3 'kind: Service'`
and compare the Service name with the `kube_state_metrics` scrape target in the
ConfigMap.

## Namespace scope responsibility

When Alloy runs with `rbac.scope=namespace` or `selectedNamespaces`, the
operator deploying the dependency is responsible for configuring
kube-state-metrics with a matching scope (for the upstream chart:
`kubeStateMetrics.rbac.useClusterRole=false`, `kubeStateMetrics.namespaces`,
and collectors without cluster-scoped objects). Check its rendered RBAC for
ClusterRoleBindings before installing.

## Deployment scenarios

| # | Scenario | Values | Example |
|---|---|---|---|
| 1 | Metrics without kube-state-metrics | `kubeStateMetrics.enabled: false` (default) | `examples/metrics-only.yaml` |
| 2 | Bundled approved dependency | `kubeStateMetrics.enabled: true` (+ package in `charts/`) | `examples/bundled-kube-state-metrics.yaml`, `examples/namespace-monitoring.yaml` (commented block) |
| 3 | Existing kube-state-metrics endpoint | `kubeStateMetrics.enabled: false` + `metrics.staticTargets` | `examples/existing-kube-state-metrics.yaml` |

All three were rendered and validated with the test fixture (scenarios 16, 17,
47 and the examples). Scenario 2 with the real approved package is pending.

The platform team can put scenario 2 (including the namespace-scoped
dependency values below) into its default platform values file and layer the
team values on top (`helm install -f platform.yaml -f team.yaml`), so
application teams only switch on signals.

## Duplicate collection protection

* The bundled Service and its Pods are excluded from Pod and Service
  annotation discovery (upstream kube-state-metrics annotates its Service with
  `prometheus.io/scrape: "true"`). Match keys: Service
  `<ksm service name>` in the release namespace; Pods with
  `app.kubernetes.io/name=<kubeStateMetrics.nameOverride>` and
  `app.kubernetes.io/instance=<release>`.
* Rendering fails when `kubeStateMetrics.enabled=true` and a static target
  points to the bundled Service: same Service name, release namespace and port
  (8080), in any DNS spelling (`<svc>`, `<svc>.<ns>`, `<svc>.<ns>.svc`,
  `<svc>.<ns>.svc.<cluster domain>`, with or without `http://`, any case).
  Not treated as duplicates: another kube-state-metrics instance (other name or
  namespace), another port of the bundled Service (for example its 8081
  self-metrics) and job names. A target given as an IP address cannot be
  recognized.
* On a multi-node DaemonSet the bundled instance is rejected (it would be
  scraped once per node); use a Deployment or `controller.singleNode=true`.
* Not detectable by the chart: another release or another Prometheus/Alloy
  scraping the same kube-state-metrics, or a kube-state-metrics instance in a
  watched namespace that is annotated and not the bundled one (it is then
  scraped by Service discovery, which is the intended behavior for scenario 3
  without a static target).

## Running kube-state-metrics namespace-scoped

The chart never deploys cluster-wide kube-state-metrics resources on its own:
what the dependency renders is decided by the approved chart and the values
under `kubeStateMetrics`. With the upstream prometheus-community chart the
defaults are **cluster-wide** (ClusterRole + ClusterRoleBinding, all
namespaces, cluster-scoped collectors such as nodes and namespaces). For
namespace-scoped operation the dependency must be configured with (upstream
key names, verify against the approved chart):

```yaml
kubeStateMetrics:
  enabled: true
  rbac:
    useClusterRole: false     # Role + RoleBinding per watched namespace
  releaseNamespace: true      # or namespaces: "a,b"
  collectors: [pods, deployments, replicasets, statefulsets, daemonsets, jobs,
               cronjobs, services, endpoints, persistentvolumeclaims,
               horizontalpodautoscalers, poddisruptionbudgets, resourcequotas,
               limitranges, ingresses, networkpolicies, replicationcontrollers]
```

Requirements and limits:

* Cluster-scoped collectors (`nodes`, `namespaces`, `persistentvolumes`,
  `storageclasses`, `certificatesigningrequests`, webhooks, ...) need a
  ClusterRole; remove them for namespace scope. Node and namespace metrics are
  then not available.
* Namespace isolation is only as strong as the dependency's RBAC. This chart
  does not verify it. Check the rendered dependency manifests for
  `ClusterRole`/`ClusterRoleBinding` before installing:
  `helm template ... | grep -E 'kind: Cluster(Role|RoleBinding)'`.
* The installer needs permission to create the Roles/RoleBindings the
  dependency renders.

## Existing external kube-state-metrics

Keep `kubeStateMetrics.enabled=false` and scrape it as a static target, see
`examples/existing-kube-state-metrics.yaml`.

## Packaging limitations

* `Chart.yaml` declares version `0.0.0` and `file://../kube-state-metrics`
  as placeholders. Helm refuses to render or install until the approved
  package is in `charts/`, even when `kubeStateMetrics.enabled=false`.
* No production dependency is shipped or downloaded by this repository. Offline
  packaging was tested only with `tests/fixtures/kube-state-metrics`.
* The Service name contract (`<release>-kube-state-metrics`, port 8080) must be
  verified with the approved chart.

## Upgrading the dependency

Change `version` in `Chart.yaml`, replace the `.tgz`, run
`helm dependency build`, run the tests, and review the dependency's images.
