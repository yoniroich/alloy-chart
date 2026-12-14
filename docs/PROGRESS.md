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
- [ ] Integration tests on a real cluster (needs approval; plan in chart/alloy/docs/testing.md).
- [ ] Replace development defaults with approved values (Alloy image tag/digest, kube-state-metrics package/version/path).

## Executed tests (2026-12-13, cloud container, not a cluster)

Tools: Helm v3.16.4 (built from source), Alloy v1.22.0 binary, kubeconform v0.6.7.
`python3 chart/alloy/tests/run_tests.py`: **115/115 passed** -
helm lint; 22 examples + 46 scenarios rendered, each `config.alloy` passed `alloy fmt` and `alloy validate`;
42 negative tests; determinism; release collisions; disabled modules; kubeconform on 8 combined renders (Kubernetes 1.30 schemas);
offline packaging (helm package + render with network disabled).

## Verified vs pending

| Verified statically | Pending (cluster or approved inputs) |
|---|---|
| Rendering, schema, validation messages | Runtime behavior of every pipeline |
| Generated Alloy config accepted by `alloy validate` v1.22.0 | Exact runtime permissions of k8sattributes and Prometheus Operator components |
| RBAC objects match the catalog; no wildcards/Secret access | kube-state-metrics Service name against the approved chart |
| Mount/Secret/port consistency, one image | Approved image tags/digests and architectures |
| Offline packaging with a fixture dependency | Packaging with the approved dependency (`helm dependency build`) |
| | OpenShift admission under restricted-v2 |

## Known limitations

* Helm refuses to render until the approved kube-state-metrics package is in `charts/`, even when it is disabled.
* Credentials rotated in existing Secrets require a Pod restart.
* OTLP queues are in memory; no persistent queue.
* Kubernetes Events and tail sampling are single-instance features.
