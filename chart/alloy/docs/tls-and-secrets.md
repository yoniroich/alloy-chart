# TLS, credentials and Secrets

The chart creates Secret volumes, read-only mounts, file paths, environment
variables and Alloy TLS/auth attributes. You only declare where the material is.

## Outbound TLS (Mimir, Loki, Tempo)

Trust resolution per destination (approved decision):

1. `<dest>.tls.caSecret` / `<dest>.tls.caConfigMap` (destination override)
2. a CA inside `<dest>.tls.secret` (`create` with `ca`, or existing with `keys.ca`)
3. `global.tls.caSecret` / `global.tls.caConfigMap` (shared organizational CA)
4. the image's system trust store

Server verification stays on. `insecureSkipVerify: true` is possible but
prints a warning. Client certificates are configured per destination in
`<dest>.tls.secret` and are **never** inherited from another destination or
from global settings.

Files are always mounted at fixed paths:

| Destination | Directory | Files |
|---|---|---|
| Mimir | `/etc/alloy/certs/mimir/` | `ca.crt`, `tls.crt`, `tls.key` (only those configured) |
| Loki | `/etc/alloy/certs/loki/` | same |
| Tempo | `/etc/alloy/certs/tempo/` | same |
| OTLP receiver (inbound) | `/etc/alloy/certs/otlp/` | `tls.crt`, `tls.key`, `ca.crt` (clientAuth) |
| Shared CA for blackbox HTTPS probes | `/etc/alloy/certs/global/` | `ca.crt` |

Each destination uses one `projected` volume (mode `0440`) that combines the CA
source and the client certificate Secret, so a CA ConfigMap and a client Secret
end up in one directory. Only the attributes that are needed are rendered:
CA only produces `ca_file` only.

### Shared CA + per-destination client certificate

```yaml
global:
  tls:
    caSecret:
      name: internal-ca          # key defaults to ca.crt
mimir:
  url: https://mimir.example.com/api/v1/push
  tls:
    secret:
      name: mimir-client-cert    # existing kubernetes.io/tls Secret
      keys:                      # which keys exist ("" = not present)
        ca: ""
        cert: tls.crt
        key: tls.key
```

### Chart-created Secret

```yaml
loki:
  tls:
    secret:
      create: true
      ca: |
        -----BEGIN CERTIFICATE-----
        ...
```

Validation fails when a certificate is given without its key (or vice versa)
or when an existing Secret declares no keys.

> Note: `tls.secret.keys.ca` defaults to `""` (no CA in the client Secret)
> because the CA normally comes from the shared CA. Set it to `ca.crt` if your
> client Secret also carries the CA.

## Inbound OTLP TLS and mutual TLS

```yaml
otlp:
  tls:
    enabled: true
    clientAuth: true            # require client certificates (mTLS)
    secret:
      name: otlp-server-cert    # keys: tls.crt, tls.key, ca.crt (customizable)
```

When TLS is terminated by an Ingress or Route, leave `otlp.tls.enabled=false`.

## Credentials

```yaml
mimir:
  auth:
    type: basic                 # none | basic | bearer
    existingSecret: mimir-creds # keys: username, password (customizable in auth.keys)
  secretHeaders:
    - name: X-Api-Key
      secretName: mimir-api-key
      key: api-key
```

Credentials reach Alloy as `secretKeyRef` environment variables
(`MIMIR_AUTH_USERNAME`, `MIMIR_AUTH_PASSWORD`, `MIMIR_AUTH_TOKEN`,
`MIMIR_HEADER_<n>`) referenced with `sys.env(...)`. Nothing sensitive is written
to the ConfigMap. Tenants (`global.tenantId` / `<dest>.tenantId`) become
`X-Scope-OrgID` (Loki uses `tenant_id`).

Inline values (`auth.username`, `tls.secret.cert`, ...) create Secrets named
`<fullname>-<dest>-auth` and `<fullname>-<dest>-tls`. **They are stored in
the Helm release history.** Prefer existing Secrets in production.

## Generic Secrets

`extraSecrets` creates any number of Secrets (map key = name, `data` or
`stringData`, `type`, `labels`, `annotations`, `immutable`). They are not
mounted automatically; use `extraSecretMounts` for advanced mounts.

## Rotation

| Change | Effect |
|---|---|
| Chart-managed Secret changed by `helm upgrade` | `checksum/secrets` changes, Pods roll |
| Existing Secret, file-based material (certificates) | Kubelet updates the mounted files after a delay; restart Pods to be sure the new files are used |
| Existing Secret, environment variables (passwords, tokens, secret headers) | Only read at Pod start: `kubectl rollout restart` |
