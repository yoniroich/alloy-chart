# Alloy Helm Chart

Production-grade, feature-driven Grafana Alloy Helm chart.

* Chart: [chart/alloy](chart/alloy) - start with its [README](chart/alloy/README.md)
* Requirements: [docs/REQUIREMENTS.md](docs/REQUIREMENTS.md)
* Decisions: [docs/DECISIONS.md](docs/DECISIONS.md)
* Progress and executed tests: [docs/PROGRESS.md](docs/PROGRESS.md)
* Integration checklist (internal environment): [chart/alloy/docs/integration-checklist.md](chart/alloy/docs/integration-checklist.md)

Status: release candidate `0.2.0-rc.1` (branch `feature/release-candidate`),
statically validated and checked with local Alloy runs; not yet tested on a
cluster.

Tests: `python3 chart/alloy/tests/run_tests.py` (needs `helm` 3 or 4, the `alloy`
binary matching `appVersion`, Python 3 with PyYAML; `kubeconform` optional).
