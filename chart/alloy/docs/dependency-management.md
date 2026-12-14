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

## Existing external kube-state-metrics

Keep `kubeStateMetrics.enabled=false` and scrape it as a static target, see
`examples/existing-kube-state-metrics.yaml`.

## Upgrading the dependency

Change `version` in `Chart.yaml`, replace the `.tgz`, run
`helm dependency build`, run the tests, and review the dependency's images.
