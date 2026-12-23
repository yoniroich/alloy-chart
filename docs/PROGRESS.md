# Progress

- [x] Prepare the Git repository and Claude Code handoff.
- [x] Restore the original requirements and record the later TLS decision.
- [x] Phase 1: architecture and roadmap approved (2026-12-13).
- [x] Phase 2: chart skeleton, values.yaml, values.schema.json, helpers, shared PodSpec.
- [x] Phase 3: controllers, ServiceAccount, Services, Secrets, automatic mounts, networking, security contexts.
- [x] Phase 4: automatic RBAC, namespace scopes, validation, minimal pipelines.
- [x] Phase 5: Pod logs (API and files), Events, journal, files, syslog, Loki processing.
- [x] Phase 6: metrics, Mimir, discovery, kubelet, cAdvisor, kube-state-metrics integration, host monitoring.
- [x] Phase 7: shared OTLP receiver, Tempo, enrichment, OTLP metrics and logs.
- [x] Phase 8: blackbox, clustering, persistence, reliability settings.
- [x] Phase 9: test suite, negative tests, offline packaging test, image inventory, documentation.
- [x] Release candidate 0.2.0-rc.1 (2026-12-21): Service discovery by default with duplicate-target handling, single-node DaemonSet mode, kube-state-metrics duplicate protection, log `app`/`service_name` labels and bounded `level`, OTLP namespace aliases, RBAC/TLS/air-gapped review, integration checklist.
- [ ] Integration tests on a real cluster (needs approval; plan in chart/alloy/docs/testing.md).
- [ ] Replace development defaults with approved values (Alloy image tag/digest, kube-state-metrics package/version/path).

## Executed tests (2026-12-21, cloud container, not a cluster)

Tools: Helm v3.16.4 and v4.0.0 (built from source), Alloy v1.22.0 binary, kubeconform v0.6.7, Python 3.
`python3 chart/alloy/tests/run_tests.py`: **147/147 passed** with Helm 3.16.4 and with Helm 4.0.0 (after merging origin/main) -
helm lint; 23 examples (strict YAML, single-node example also with optional settings enabled) + 62 scenarios rendered, each `config.alloy` passed `alloy fmt`, `alloy validate`
and the wiring check (no dangling components, every source forwards); 54 negative tests; determinism;
release collisions; disabled modules; kubeconform on 8 combined renders (Kubernetes 1.30 schemas);
offline packaging (helm package + render with network disabled, fixture dependency; tests/ and docs/ excluded, examples/ included);
2 local runtime checks with real `alloy run` processes (log processing; Service discovery dedup + node filter).

Previous run (2026-12-13, 0.1.0): 115/115.

## Verified vs pending

| Implemented + statically validated | Verified with local Alloy runs (no cluster) | Pending organizational inputs | Pending cluster integration testing |
|---|---|---|---|
| Rendering, schema, validation messages for all features | Bounded `level` label, empty-line drop, `trace_id` as structured metadata | Approved Alloy image tag/digest and registry | Runtime behavior of every pipeline end to end |
| Generated config accepted by `alloy validate` v1.22.0 | Two Services selecting one Pod -> one scrape target | Approved kube-state-metrics package, version, values | RBAC sufficiency (no `forbidden`), especially k8sattributes without ReplicaSets and Prometheus Operator |
| RBAC objects match the catalog; no wildcards/Secret access | DaemonSet endpoint node filter via `sys.env("NODE_NAME")` | CA, client certificates, credentials, endpoints, tenants | kube-state-metrics Service name and RBAC scope with the approved chart |
| Mount/Secret/env consistency, disabled destinations create nothing | | | OpenShift admission under restricted-v2 |
| Single-node mode and multi-node protections | | | Single-node k3s scenario |
| Offline packaging with a fixture dependency | | | Tempo metrics generator labels from the real spans |

## Known limitations

* Helm refuses to render until the approved kube-state-metrics package is in `charts/`, even when it is disabled.
* Credentials rotated in existing Secrets require a Pod restart.
* OTLP queues are in memory; no persistent queue.
* Kubernetes Events and tail sampling are single-instance features (or `controller.singleNode`).
* `controller.singleNode` cannot verify the node count; a second node causes duplicates unless the Pod is pinned.
* ServiceMonitor/PodMonitor and annotation discovery are not deduplicated against each other.
* Whether k8sattributes overwrites attributes that already exist on incoming data is not documented by Alloy; verify before `traces.namespace.mode=kubernetes`.
* Regex masking of sensitive log data is best effort.
