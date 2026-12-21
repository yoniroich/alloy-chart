# Architecture

Status: approved in Phase 1 (2026-12-13) with the kube-state-metrics simplification; implemented in `chart/alloy`.

The detailed, maintained description lives with the chart:

* [chart/alloy/docs/architecture.md](../chart/alloy/docs/architecture.md) - feature resolution, ConfigMap assembly, pipeline diagrams
* [chart/alloy/docs/rbac.md](../chart/alloy/docs/rbac.md) - least-privilege RBAC and namespace scopes
* [chart/alloy/docs/tls-and-secrets.md](../chart/alloy/docs/tls-and-secrets.md) - TLS and Secret precedence
* [chart/alloy/docs/dependency-management.md](../chart/alloy/docs/dependency-management.md) - offline kube-state-metrics dependency
* [chart/alloy/docs/compatibility.md](../chart/alloy/docs/compatibility.md) - workload modes, versions, compatibility risks
* [chart/alloy/docs/clustering-and-persistence.md](../chart/alloy/docs/clustering-and-persistence.md) - storage and HA
* [chart/alloy/docs/testing.md](../chart/alloy/docs/testing.md) - validation plan
* [chart/alloy/docs/single-node.md](../chart/alloy/docs/single-node.md) - single-node DaemonSet mode
* [chart/alloy/docs/otlp-and-tempo.md](../chart/alloy/docs/otlp-and-tempo.md) - OTLP pipeline, namespace attributes, Tempo
* [chart/alloy/docs/integration-checklist.md](../chart/alloy/docs/integration-checklist.md) - first installation in the internal environment

Summary:

1. One feature-resolution helper (`alloy.features`) drives config, RBAC, mounts, ports and validation.
2. `config.alloy` is assembled from chart-owned fragments; every signal has one hub component, so users never wire components.
3. RBAC comes from a capability -> permission catalog; namespace scope by default; cluster scope and nodes/proxy are explicit opt-ins.
4. One TLS/credential model per destination produces the projected volume, the mount, the env vars and the Alloy TLS block.
5. Metrics discovery is annotation-driven (Pods and Services) with built-in duplicate-target handling; logs get bounded `app`/`service_name`/`level` labels.
6. Topology protections (replicas, DaemonSet) are derived in `alloy.features` (`multiReplica`, `perNode`, `singleNode`).
7. Two images at most: Alloy (also used for validation) and the optional approved kube-state-metrics dependency.
