# Compatibility

## Versions

| Item | Value | Status |
|---|---|---|
| Chart version | `0.2.0-rc.1` | Independent of everything below |
| Alloy appVersion | `v1.22.0` | Development default, pending approval. All rendered configs pass `alloy validate` of v1.22.0 |
| Minimum Alloy | `v1.9.0` | First release with `alloy validate` (used by the init container) |
| kube-state-metrics chart | `0.0.0` placeholder | Supplied by the platform team |
| kube-state-metrics image | Defined by its chart | Supplied by the platform team |
| Kubernetes | `>=1.25` (`kubeVersion`) | EndpointSlice v1, PodDisruptionBudget policy/v1, seccompProfile |
| OpenShift | 4.x restricted-v2 SCC for the default feature set | See [openshift.md](openshift.md) |

Component stability (Alloy v1.22.0 documentation): all components used by
default are generally available. The chart does not enable experimental
features (Remote Write v2, raw syslog format) and keeps
`--stability.level=generally-available`. When moving to another Alloy version,
run `tests/run_tests.py` with that `alloy` binary.

## Controller compatibility

| Feature | Deployment | StatefulSet | DaemonSet | Notes |
|---|---|---|---|---|
| OTLP receiver, traces, OTLP metrics/logs | yes | yes | yes | Tail sampling: single replica only |
| Pod logs via API | yes | yes | yes (node-filtered) | >1 replica needs clustering |
| Pod logs from files, journal, custom files | no | no | yes | `logs.hostAccess.enabled` |
| Kubernetes Events | 1 replica | 1 replica | only `singleNode` | Not clusterable |
| Annotation / label Pod discovery | yes | yes | yes (node-filtered) | >1 replica needs clustering |
| Service discovery | yes | yes | yes (endpoints on own node) | On by default |
| ServiceMonitor/PodMonitor | yes | yes | only `singleNode` | |
| Kubelet / cAdvisor | yes | yes | yes (own node) | `rbac.scope=cluster` |
| kube-state-metrics, blackbox, static targets, node exporters | yes | yes | only `singleNode` | Would be scraped once per node |
| Tail sampling | 1 replica | 1 replica | only `singleNode` | |
| Host metrics (unix exporter) | no | no | yes | `host.hostAccess.enabled` |
| Clustering | yes | yes | no | |
| Persistence | 1 replica (PVC) | volumeClaimTemplates | `persistence.hostPath` | |

Combinations marked "no" fail rendering with an explanation. `singleNode` is
`controller.singleNode=true`, see [single-node.md](single-node.md).

## Feature compatibility with RBAC scope

| Feature | namespace | selectedNamespaces | cluster |
|---|---|---|---|
| Pod/Service discovery, Pod logs, Events, monitors | yes | yes | yes |
| k8sattributes | yes | only with one namespace | yes |
| Kubelet / cAdvisor | no | no | yes (+ `allowClusterResources`) |
| Everything without API access | yes | yes | yes |
