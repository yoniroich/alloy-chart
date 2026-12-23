# Troubleshooting

| Symptom | Likely cause | Check |
|---|---|---|
| `helm template` fails: missing in charts/ directory: kube-state-metrics | Approved dependency not vendored yet | [dependency-management.md](dependency-management.md) |
| Rendering fails with `[alloy chart] <path>: ...` | Validation; the message names the value to change | Fix the named value |
| Pod stuck in `Init:Error` | `config-validation` rejected the config (usually `extraConfig`) | `kubectl logs <pod> -c config-validation` |
| `forbidden: ... cannot list resource` in Alloy logs | RBAC mode manual/disabled, or custom components without `rbac.extraRules` | `kubectl auth can-i ... --as=system:serviceaccount:<ns>:<sa>` |
| No metrics from a Pod | Missing `prometheus.io/scrape: "true"` annotation, Pod outside watched namespaces | Alloy UI -> `discovery.relabel.annotated_pods` |
| x509 errors to a destination | CA not configured, wrong key name | `kubectl exec <pod> -- ls /etc/alloy/certs/<dest>`; check `<dest>.tls` and `global.tls` |
| 401/403 from destination | Wrong Secret key / tenant | env vars `<DEST>_AUTH_*`; `tenantId` |
| CreateContainerConfigError | A referenced Secret or key does not exist | `kubectl describe pod` |
| Duplicate series / logs | Several releases collect the same namespace | Use one release per scope |
| A Service is not scraped | Service not annotated, endpoint not ready, Pod itself annotated (then it is scraped as `job="kubernetes-pods"`), or port not part of the Service | Alloy UI -> `discovery.relabel.annotated_services` |
| Rendering fails: "would be scraped once per node" / Events on daemonset | Cluster-wide source on a multi-node DaemonSet | Separate Deployment release, or `controller.singleNode=true` on a single-node cluster ([single-node.md](single-node.md)) |
| Duplicate series after adding a node to a single-node cluster | `controller.singleNode=true` with more than one node | Pin with `controller.nodeSelector` or disable singleNode |
| No `level` label on some logs | Value outside the fixed set, or no `level=`/`lvl=`/`severity=` key | Expected; see docs/architecture.md |
| Kubelet scrape x509 error | Kubelet serving certs not signed by the cluster CA | `metrics.kubelet.insecureSkipVerify` (document the risk) or `accessMode: apiserverProxy` |

Alloy UI (component graph, health, live debugging):
`kubectl -n <ns> port-forward svc/<fullname> 12345` and open http://localhost:12345.
