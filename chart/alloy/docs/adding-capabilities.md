# Adding a new capability

Example: a new log source `logs.example`.

1. **values.yaml**: add `logs.example.enabled: false` with comments. Add it to
   `values.schema.json` (keep `additionalProperties: false`).
2. **_features.tpl**: add one line under capabilities:
   `{{- $_ := set $c "exampleLogs" (and $logs $l.example.enabled) -}}`.
   If it calls the Kubernetes API, add it to `$namespacedApi` or `$clusterApi`.
3. **_rbac.tpl**: if it calls the API, add a catalog entry
   (`exampleLogs: [["", "pods", ["list", "watch"], false]]`) and activate it in
   `alloy.rbacRules`. Verify the exact permissions against the component source.
4. **config/logs/example.alloy**: write the fragment. Forward to the hub of the
   signal (`loki.process.logs_common.receiver`). Use `alloy.namespacesBlock`
   for discovery, `toJson` for every user value, and a unique component label.
5. **configmap.yaml**: include the fragment when the capability is active.
6. **_pod.tpl**: only if it needs ports, volumes or env.
7. **_validation.tpl**: add checks for unsupported controller/scope combinations.
8. **Tests**: add a scenario (and negative tests) in `tests/run_tests.py`;
   add an example if it is user-facing. Run `python3 tests/run_tests.py`.
9. **Docs**: rbac.md matrix, compatibility.md, README table.

Keep fragments focused on one responsibility and avoid new helpers unless
two fragments need the same logic.
