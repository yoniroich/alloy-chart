# Tests

## Static test suite (no cluster)

```bash
# requires helm 3.x and the alloy binary matching appVersion; kubeconform optional
python3 tests/run_tests.py            # all
python3 tests/run_tests.py -k scenario   # subset
```

Covers: `helm lint`; rendering of all 23 examples (strict YAML: duplicate keys
rejected; the single-node example is also rendered with its optional settings
uncommented) and 62 scenarios; `alloy fmt`
(syntax) and `alloy validate` on every generated `config.alloy`; a wiring
check on every config (no unreferenced components, every source forwards
somewhere); JSON schema validation; kubeconform; 54 negative tests;
determinism; release-name collisions; disabled-module checks; image
inventory; Secret/mount consistency; RBAC hygiene (no wildcards, no Secret
access, no ClusterRoleBinding outside cluster scope, bindings to the right
ServiceAccount namespace); token mounting; offline packaging (package + render
with the network disabled; the package must not contain `tests/` or `docs/`
and must contain every file of `examples/`).

Local runtime checks (real `alloy run` processes, synthetic inputs, no
Kubernetes):

* log processing: the chart's `loki.process "logs_common"` reads a file with
  plain-text, key=value, JSON and empty lines; asserts the bounded `level`
  label, dropped empty lines and `trace_id` as structured metadata;
* Service discovery: the chart's relabel rules for a multi-node DaemonSet are
  applied to synthetic EndpointSlice targets; asserts the node filter, not-ready
  / non-Service-port / Pod-annotated exclusions and that two Services selecting
  one Pod become one scrape target.

The kube-state-metrics dependency is replaced by `tests/fixtures/kube-state-metrics`
in a temporary copy of the chart. The fixture is excluded by `.helmignore`.

`alloy fmt` uses tabs, so the generated file is checked for valid syntax, not
for byte-identical formatting.

## Integration test plan (requires a cluster and approval)

Not executed yet. Run in a disposable namespace:

| # | Scenario | Verify |
|---|---|---|
| 1 | metrics-only | Pod Ready; `kubectl auth can-i list pods -n <ns>` yes, other ns no; series `up{job="integrations/alloy"}` in Mimir |
| 2 | logs-only | logs `{namespace="<ns>"}` in Loki; no duplicates after Pod restart |
| 3 | traces-only | send a span with `telemetrygen traces --otlp-insecure --otlp-endpoint <svc>:4317`; trace visible in Tempo |
| 4 | multi-namespace | Roles in both namespaces; logs from both; none from a third |
| 5 | cluster-monitoring | kubelet/cAdvisor series; ClusterRoleBinding present |
| 6 | k8sattributes | spans carry `k8s.pod.name`; no RBAC errors in logs (pending verification of exact permissions) |
| 7 | ServiceMonitor/PodMonitor | with Prometheus Operator CRDs installed; targets appear (pending verification of exact permissions) |
| 8 | mutual-tls | destinations accept client certs; OTLP rejects clients without certs |
| 9 | clustering (3 replicas) | each target scraped once (`count by (__name__, instance)`); rolling update without gaps |
| 10 | daemonset files/host | one collector per node; host metrics match `node` values |
| 11 | OpenShift restricted-v2 | Pod admitted without custom SCC for the default feature set |
| 12 | bundled kube-state-metrics | Service name matches the scrape target; dependency RBAC scope as intended |

Useful commands:

```bash
kubectl -n <ns> get all,roles,rolebindings,secrets,cm -l app.kubernetes.io/instance=<release>
kubectl -n <ns> logs deploy/<fullname> -c config-validation
kubectl -n <ns> logs deploy/<fullname> -c alloy | grep -iE 'error|forbidden'
kubectl -n <ns> port-forward svc/<fullname> 12345   # Alloy UI: component health
```
