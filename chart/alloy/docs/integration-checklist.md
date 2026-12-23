# Integration checklist (internal environment)

Work through this list in a disposable namespace first. Nothing here contains
organization-specific values; fill them in from your platform documentation.

## 1. Before installing

- [ ] **Registry**: the Alloy image is mirrored. Set either
      `image.registry: <registry/path>` or `global.imageRegistry: <registry/path>`
      **together with** `image.registry: ""` (see [air-gapped.md](air-gapped.md)).
      Add `global.imagePullSecrets` if the registry needs credentials.
- [ ] **Approved Alloy image**: set `image.tag` (and `image.digest`) to the
      approved version (minimum v1.9.0 for `alloy validate`). Run
      `tests/run_tests.py` with the matching `alloy` binary if it differs from v1.22.0.
- [ ] **kube-state-metrics**: put the approved package into `chart/alloy/charts/`,
      set `version`/`repository` in `Chart.yaml`, run `helm dependency build`
      (offline), commit `Chart.lock` + `.tgz`. Verify the Service name contract
      and the dependency's RBAC (no ClusterRoleBinding for namespace scope).
      See [dependency-management.md](dependency-management.md). Without it,
      Helm refuses to render even with `kubeStateMetrics.enabled=false`.
- [ ] **Namespace**: create the release namespace (and every namespace in
      `rbac.namespaces`) beforehand; the chart does not create namespaces.
      The installer needs to create Roles/RoleBindings there.
- [ ] **Secrets** (existing Secrets recommended), in the release namespace:
      shared CA (`global.tls.caSecret` or `caConfigMap`), per-destination client
      certificate Secrets (`<dest>.tls.secret.name`, key names via `keys`),
      credentials (`<dest>.auth.existingSecret`), Secret-backed headers
      (`<dest>.secretHeaders`), inbound OTLP server certificate if `otlp.tls`.
- [ ] **Endpoints**: `mimir.url` (…/api/v1/push), `loki.url`
      (…/loki/api/v1/push), `tempo.endpoint` (`host:4317` for gRPC, or URL with
      `tempo.protocol: http`).
- [ ] **Tenants**: `global.tenantId` or `<dest>.tenantId` per destination.
- [ ] **Labels**: `global.clusterName` (set `global.requireClusterName: true`
      in the platform values) and `global.environment`.
- [ ] **OpenShift**: `openshift.enabled: true`. The default feature set runs
      under `restricted-v2`; host monitoring, node log files and hostPath
      persistence need a custom SCC (see [openshift.md](openshift.md)).

## 2. Recommended first installation

```bash
helm template alloy ./alloy -n <ns> -f platform.yaml -f examples/namespace-monitoring.yaml > /tmp/render.yaml
grep -E '^\s+image:' /tmp/render.yaml | sort -u        # only approved images
grep -E 'kind: (Cluster)?Role' -A3 /tmp/render.yaml    # expected RBAC only
helm install alloy ./alloy -n <ns> -f platform.yaml -f examples/namespace-monitoring.yaml
kubectl -n <ns> rollout status deploy/alloy
```

Then add traces (`examples/traces-only.yaml` settings) and, if wanted,
kube-state-metrics. Single-node k3s: `examples/single-node-monitoring.yaml`.

## 3. RBAC verification

```bash
SA=system:serviceaccount:<ns>:<sa>
kubectl auth can-i list pods -n <ns> --as=$SA              # yes (metrics/logs)
kubectl auth can-i list endpointslices.discovery.k8s.io -n <ns> --as=$SA   # yes (service discovery)
kubectl auth can-i get pods/log -n <ns> --as=$SA           # yes (logs)
kubectl auth can-i list events -n <ns> --as=$SA            # yes only with logs.events
kubectl auth can-i get secrets -n <ns> --as=$SA            # no
kubectl auth can-i list pods -n kube-system --as=$SA       # no (namespace scope)
kubectl -n <ns> logs deploy/alloy -c alloy | grep -i forbidden   # empty
```

## 4. Verify received data

- Metrics: `up{job="integrations/alloy"}`; annotate a test Pod
  (`prometheus.io/scrape: "true"`, `prometheus.io/port`) and check
  `up{job="kubernetes-pods", namespace="<ns>"}`; for Services
  `up{job="kubernetes-services"}`; check one series per Pod
  (`count by (pod) (up{job=~"kubernetes-.*"})`).
- kube-state-metrics: `kube_pod_info{namespace="<ns>"}`, exactly one series per Pod.
- Logs: `{namespace="<ns>"}`, check labels `app`, `service_name`, `level`;
  Events: `{job="integrations/kubernetes/eventhandler"}`.
- Traces: send a test span (for example `telemetrygen traces --otlp-insecure
  --otlp-endpoint alloy.<ns>.svc:4317`, if that tool is approved) and find it in
  Tempo; check `service.name` and `k8s.namespace.name` attributes; check span
  metrics / service graph series if the metrics generator is enabled.

## 5. Troubleshooting

- Pod `Init:Error`: `kubectl -n <ns> logs <pod> -c config-validation`.
- Component health: `kubectl -n <ns> port-forward svc/alloy 12345`, open the UI.
- x509 errors: check `/etc/alloy/certs/<dest>/` in the Pod and the CA settings.
- 401/403: credentials Secret keys and tenant headers.
- More: [troubleshooting.md](troubleshooting.md).
