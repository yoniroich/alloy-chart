# RBAC and namespace-scoped monitoring

The chart computes RBAC from the enabled features (`templates/_rbac.tpl`). It
never parses Alloy configuration, never uses wildcards and never grants
Secret or ConfigMap access (mounting a Secret needs no API permission).

## Permission matrix

| Capability | apiGroup | Resource | Verbs | Scope |
|---|---|---|---|---|
| Shared Pod discovery (annotation/label discovery, Pod logs) | "" | pods | get, list, watch | namespaced |
| Pod logs via API | "" | pods/log | get | namespaced |
| Kubernetes Events | "" | events | get, list, watch | namespaced |
| Service discovery (**on by default** with metrics) | "" / discovery.k8s.io | services, pods / endpointslices | list, watch | namespaced |
| ServiceMonitor | monitoring.coreos.com (+ core, discovery.k8s.io) | servicemonitors (+ services, endpoints, pods, endpointslices) | get, list, watch | namespaced |
| PodMonitor | monitoring.coreos.com (+ core) | podmonitors (+ pods) | get, list, watch | namespaced |
| k8sattributes | "" | pods | get, list, watch | namespaced (ReplicaSets are no longer watched by Alloy v1.22) |
| Kubelet / cAdvisor | "" | nodes | get, list, watch | cluster |
| Kubelet direct | "" | nodes/metrics | get | cluster |
| Kubelet via API proxy | "" | nodes/proxy | get | cluster (needs `allowNodeProxy`) |
| Self-monitoring, OTLP, blackbox, static targets, host, kube-state-metrics scraping, syslog, clustering | none | | | |

Identical apiGroup/resource pairs from different capabilities are merged and
their verbs deduplicated. When no rule is needed, no Role/Binding is created
and `automountServiceAccountToken` is `false`.

Default permissions per signal (namespace scope, release namespace only):

| Values | Role rules |
|---|---|
| `metrics.enabled` | pods get/list/watch; services list/watch; endpointslices list/watch |
| `logs.enabled` | pods get/list/watch; pods/log get |
| `logs.events.enabled` | + events get/list/watch |
| `traces.enabled` | none (no Role, no token mounted) |
| `metrics.serviceDiscovery.enabled=false` | removes services and endpointslices |

Enabling Service discovery by default adds read access to Service objects and
EndpointSlices (names, ports, Pod IPs) in the watched namespaces. Neither
contains Secret data.

## Verified statically vs at runtime

| Verified by static rendering (tests) | Needs runtime cluster validation |
|---|---|
| Exact Role/ClusterRole rules per feature combination | That Alloy works with exactly these rules (no `forbidden` errors) |
| No wildcards, no Secret/ConfigMap access, no ClusterRoleBinding outside cluster scope | k8sattributes with pods only (no ReplicaSets) |
| One Role + RoleBinding per selected namespace, bindings to the release ServiceAccount | Prometheus Operator components (servicemonitors/podmonitors) |
| Disabled features add no rules; no token when no rule | Kubelet `nodes/metrics` vs `nodes/proxy` on the target distribution |
| Same namespace list for RBAC and discovery | Installer permission to create Roles in foreign namespaces |

> These permissions follow the Alloy component documentation. The k8sattributes
> and Prometheus Operator components are marked "pending integration test"
> in [testing.md](testing.md): verify on a cluster with
> `kubectl auth can-i --as=system:serviceaccount:<ns>:<sa> ...` and the Alloy UI.

## Scopes

| `rbac.scope` | Objects | Discovery |
|---|---|---|
| `namespace` (default) | Role + RoleBinding in the release namespace | `namespaces { names = [<release ns>] }` |
| `selectedNamespaces` | Role + RoleBinding in each of `rbac.namespaces` (one ServiceAccount in the release namespace) | `names = rbac.namespaces` |
| `selectedNamespaces` + `useSharedClusterRole` | One ClusterRole bound only by RoleBindings | same |
| `namespace`/`selectedNamespaces` + `existingClusterRole` | Only RoleBindings to that ClusterRole | same |
| `cluster` | ClusterRole + ClusterRoleBinding | all namespaces |

The namespace list is entered once (`rbac.namespaces`) and used for both
permissions and discovery: Alloy watches only those namespaces instead of
discovering cluster-wide and filtering afterwards.

Cluster-scoped resources (nodes) are only possible with `rbac.scope=cluster`
and `rbac.allowClusterResources=true`; `nodes/proxy` additionally needs
`rbac.allowNodeProxy=true`. Anything else fails rendering with the values path
to change.

Names: objects in the release namespace use `<fullname>`; ClusterRoles,
ClusterRoleBindings and objects in other namespaces use
`<fullname>-<release namespace>` so releases never collide.

## Modes

* `auto`: the chart creates the RBAC above.
* `manual`: nothing is created; `NOTES.txt` prints the exact rules to grant.
* `disabled`: nothing is created or printed.

Use `serviceAccount.create=false` + `serviceAccount.name` for an existing
ServiceAccount. Custom `extraConfig` components need `rbac.extraRules`
(namespaced) or `rbac.extraClusterRules` (scope `cluster` only).

## Installer permissions

The identity running `helm install` must be allowed to create Roles and
RoleBindings in every namespace of `rbac.namespaces` (and ClusterRoles for
cluster scope). Kubernetes also requires it to hold the permissions it grants.

## kube-state-metrics

The dependency has its own ServiceAccount and RBAC, managed by its own chart.
This chart does not synchronize scopes: when Alloy is namespace-scoped, make
sure the kube-state-metrics values you deploy are restricted the same way.
See [dependency-management.md](dependency-management.md).

## Verify

```bash
SA=system:serviceaccount:observability:alloy
kubectl auth can-i list pods -n observability --as=$SA         # yes
kubectl auth can-i list pods -n other --as=$SA                 # no (namespace scope)
kubectl auth can-i get secrets -n observability --as=$SA       # no
kubectl auth can-i list nodes --as=$SA                         # no unless cluster scope
```
