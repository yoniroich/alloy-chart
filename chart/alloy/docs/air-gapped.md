# Air-gapped installation

1. Mirror the Alloy image (see [IMAGES.md](../IMAGES.md)) and the approved
   kube-state-metrics image (if used).
2. Vendor the approved kube-state-metrics chart into `charts/` and commit
   `Chart.lock` (see [dependency-management.md](dependency-management.md)).
3. Package once: `helm package chart/alloy` produces a self-contained `.tgz`.
4. Install from the package with values like `examples/air-gapped.yaml`:

```yaml
global:
  imageRegistry: registry.example.local/mirror
  imagePullSecrets: [{name: example-registry}]
  tls:
    caConfigMap: {name: internal-ca}
  proxy:
    httpsProxy: http://proxy.example.local:3128
    noProxy: .svc,.cluster.local,10.0.0.0/8
image:
  registry: ""          # use global.imageRegistry
```

What the chart guarantees:

* no runtime downloads, no remote configuration, no public endpoints by default
* anonymous usage reporting disabled (`--disable-reporting`)
* no Helm `lookup`, so `helm template` and GitOps render offline
* rendering the packaged chart was tested with the network disabled
  (`tests/run_tests.py`, "offline packaging")

Proxy variables are only used by destination clients
(`proxy_from_environment = true`); scrapes inside the cluster are not proxied
as long as `noProxy` covers cluster addresses.
