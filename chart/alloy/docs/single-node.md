# Single-node clusters

For a cluster with exactly one node (for example k3s on one VM) one Alloy Pod
can collect everything: host metrics, Pod logs, Kubernetes Events, application
metrics, kube-state-metrics, kubelet/cAdvisor (when authorized) and OTLP.

```yaml
controller:
  type: daemonset
  singleNode: true
  nodeSelector:                       # recommended
    kubernetes.io/hostname: <node>
```

Complete example: [examples/single-node-monitoring.yaml](../examples/single-node-monitoring.yaml).

## Why a flag is needed

Host metrics need a DaemonSet (one Pod per node with hostPath mounts). On a
normal multi-node DaemonSet, cluster-wide sources would be collected by every
Pod, so the chart rejects them. `controller.singleNode=true` tells the chart
that there is only one Pod and lifts exactly these protections:

| Source | Multi-node DaemonSet | `singleNode: true` |
|---|---|---|
| Host metrics (`host.enabled`) | yes | yes |
| Pod logs, annotated Pods | yes, node-local | yes |
| Annotated Services | yes, only endpoints on the Pod's node | yes, all endpoints |
| Kubernetes Events | rejected | allowed |
| kube-state-metrics (bundled) | rejected | allowed |
| Static targets, node exporter targets, blackbox | rejected | allowed |
| ServiceMonitor / PodMonitor | rejected (ServiceMonitor) | allowed |
| Tail sampling | rejected | allowed |
| Clustering | rejected | rejected |

Nothing else changes:

* RBAC stays namespace-scoped unless you set `rbac.scope=cluster` yourself
  (needed for kubelet/cAdvisor, as on every controller type).
* No extra image, no Helm `lookup`, no live cluster query.
* Host access still needs the explicit approvals `host.hostAccess.enabled`
  and (for host network metrics) `host.hostAccess.hostNetwork`.
* `controller.singleNode` on a Deployment or StatefulSet is rejected; replica
  protections for Deployments/StatefulSets are unchanged.

## What the flag cannot do

The chart renders offline and cannot count the nodes. The flag is your
statement, not a check. If the cluster grows:

* every new node gets an Alloy Pod (DaemonSet), and each Pod collects Events,
  kube-state-metrics, static/blackbox targets and ServiceMonitors again:
  duplicate series and log lines (Mimir may reject them as out-of-order or
  duplicate samples, Loki stores the Events several times);
* tail sampling decisions are made per Pod with partial traces.

Prevent this by pinning the Pod with `controller.nodeSelector` (or
`controller.affinity`) to the node name. A new node then gets no Alloy Pod at
all (no host metrics there either) until you change the configuration.

When moving to a multi-node cluster, set `singleNode: false` and split the
cluster-wide sources into a separate Deployment release, for example
`examples/namespace-monitoring.yaml` plus a DaemonSet release for host metrics
and Pod logs.

## Verify

```bash
kubectl get nodes                       # exactly one node
kubectl -n <ns> get ds <fullname> -o wide   # DESIRED = 1
```
