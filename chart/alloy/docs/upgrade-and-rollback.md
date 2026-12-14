# Upgrade and rollback

## Upgrade

```bash
helm diff upgrade alloy ./alloy -n observability -f values.yaml   # if the helm-diff plugin is available
helm upgrade alloy ./alloy -n observability -f values.yaml
kubectl -n observability rollout status deploy/alloy               # or ds/ / sts/
```

* Config or chart-managed Secret changes roll the Pods (checksum annotations).
* The `config-validation` init container stops a rollout with an invalid
  configuration before the running Pods are replaced.
* Changing `controller.type` replaces the workload (one controller is deleted,
  another created): expect a short gap.
* Changing the Alloy image: check the Alloy release notes and run
  `tests/run_tests.py` with the new `alloy` binary first.
* Changing `rbac.scope` adds/removes Roles in other namespaces; the installer
  needs rights there.

## Rollback

```bash
helm history alloy -n observability
helm rollback alloy <revision> -n observability
```

Rollback restores manifests and chart-managed Secrets of that revision.
Existing (external) Secrets and PVC contents are not rolled back.
