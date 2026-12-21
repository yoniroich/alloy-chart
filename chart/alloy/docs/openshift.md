# OpenShift

Set `openshift.enabled: true`. The chart then omits `runAsUser`, `runAsGroup`
and `fsGroup` so the `restricted-v2` SCC assigns an arbitrary UID. Everything
else (non-root, no privilege escalation, all capabilities dropped,
read-only root filesystem, seccomp RuntimeDefault) is compatible with
`restricted-v2`. Writable paths are emptyDir (`/tmp`, storage) or a PVC.

On plain Kubernetes the chart runs as UID/GID 473 (the `alloy` user that
exists in the official image) because the image's default user is root and
`runAsNonRoot` would otherwise reject it.

The chart never creates or modifies SCCs. These features need a custom SCC
granted to the Alloy ServiceAccount by a cluster administrator:

| Feature | Needs |
|---|---|
| `host.enabled` | hostPath volumes (`/proc`, `/sys`, `/`), and `hostNetwork` when `host.network=true` |
| `logs.pods.mode=files`, `logs.journal`, `logs.files` | hostPath volume (`logs.hostAccess.rootPath`), often SELinux context allowing reads of `/var/log` |
| `persistence.hostPath` (DaemonSet) | hostPath volume |
| Kubelet direct scraping | network access to node port 10250 |
| `controller.singleNode` with `host.enabled` | same as `host.enabled` (the flag itself needs nothing) |

## Route

```yaml
route:
  enabled: true
  host: otlp.apps.example.com
  termination: edge        # edge | passthrough | reencrypt
  port: otlp-http          # otlp-grpc requires passthrough/reencrypt and HTTP/2 support
```

Only OTLP ports can be exposed; the management endpoint stays private.
