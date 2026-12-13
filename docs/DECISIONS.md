# Decisions

## Approved: Shared outbound CA with per-destination override

Mimir, Loki and Tempo use a shared internal CA. Resolve trust as destination override, then shared CA Secret, then system trust if no custom CA is configured. Keep server verification enabled by default. Each destination supports its own client certificate and private key; do not inherit client credentials from other destinations. The private key stays local. Keep internal endpoints and credentials out of the generic chart.

## Approved constraints

Namespace-scoped permissions by default; explicit opt-in for cluster-wide permissions. Support existing and chart-managed Secrets per the brief; prefer existing Secret references in production. Support private registries and offline use with at most two standard runtime images, reusing the approved kube-state-metrics chart. Its exact source and version are not provided here; verify in Phase 1.
