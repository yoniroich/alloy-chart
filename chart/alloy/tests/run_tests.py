#!/usr/bin/env python3
"""
Static test suite for the Alloy chart.

Requirements on PATH: helm (3.x), alloy (same version as the chart appVersion).
Optional: kubeconform (Kubernetes schema validation).

What it does (no cluster access, no deployment):
  * helm lint
  * renders every example and every scenario below with helm template
  * extracts config.alloy and runs `alloy fmt` (syntax) and `alloy validate`
  * checks generic invariants on every render (one controller, images, RBAC,
    mounts, Secret references, determinism, duplicate component labels, ...)
  * scenario-specific assertions and negative (must-fail) tests
  * offline packaging: helm package + render of the .tgz with the network disabled

The kube-state-metrics dependency is NOT shipped. Tests copy the chart into a
temporary directory and add tests/fixtures/kube-state-metrics as charts/ entry.

Usage:  python3 tests/run_tests.py [-k substring] [--keep]
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

import yaml

CHART_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIXTURE = os.path.join(CHART_DIR, "tests", "fixtures", "kube-state-metrics")
KUBE_VERSION = os.environ.get("KUBE_VERSION", "1.30.0")
CONTROLLER_KINDS = {"Deployment", "DaemonSet", "StatefulSet"}

RESULTS = []


def run(cmd, env=None, check=False):
    p = subprocess.run(cmd, capture_output=True, text=True, env=env)
    if check and p.returncode != 0:
        raise RuntimeError(f"{' '.join(cmd)} failed:\n{p.stdout}\n{p.stderr}")
    return p


def record(name, ok, detail=""):
    RESULTS.append((name, ok, detail))
    mark = "PASS" if ok else "FAIL"
    print(f"[{mark}] {name}" + (f"\n       {detail}" if detail and not ok else ""))


# ----------------------------------------------------------------------------
# rendering helpers
# ----------------------------------------------------------------------------
class Render:
    def __init__(self, text):
        self.text = text
        self.docs = [d for d in yaml.safe_load_all(text) if d]

    def kind(self, kind):
        return [d for d in self.docs if d.get("kind") == kind]

    def one(self, kind, name=None):
        items = [d for d in self.kind(kind) if name is None or d["metadata"]["name"] == name]
        assert len(items) == 1, f"expected one {kind} {name or ''}, found {len(items)}"
        return items[0]

    @property
    def controller(self):
        items = [d for d in self.docs if d.get("kind") in CONTROLLER_KINDS
                 and d["metadata"].get("labels", {}).get("app.kubernetes.io/name") == "alloy"]
        assert len(items) == 1, f"expected exactly one Alloy controller, found {len(items)}"
        return items[0]

    @property
    def pod(self):
        return self.controller["spec"]["template"]["spec"]

    @property
    def config(self):
        for cm in self.kind("ConfigMap"):
            if "config.alloy" in cm.get("data", {}):
                return cm["data"]["config.alloy"]
        raise AssertionError("no config.alloy ConfigMap")

    def container(self, name="alloy"):
        return next(c for c in self.pod["containers"] if c["name"] == name)

    def rules(self, kind):
        out = []
        for r in self.kind(kind):
            out.extend(r.get("rules") or [])
        return out


def helm_template(chart, values_files=(), sets=(), release="test", namespace="observability",
                  extra=()):
    cmd = ["helm", "template", release, chart, "-n", namespace, "--kube-version", KUBE_VERSION]
    for f in values_files:
        cmd += ["-f", f]
    for s in sets:
        cmd += ["--set", s]
    cmd += list(extra)
    return run(cmd)


def write_values(tmp, name, data):
    path = os.path.join(tmp, f"{name}.values.yaml")
    with open(path, "w") as fh:
        if isinstance(data, str):
            fh.write(data)
        else:
            yaml.safe_dump(data, fh)
    return path


# ----------------------------------------------------------------------------
# generic invariants, applied to every successful render
# ----------------------------------------------------------------------------
COMPONENT_RE = re.compile(r'^\s*([a-z_]+(?:\.[a-z_]+)+)\s+"([^"]+)"\s*\{', re.M)


def check_invariants(r: Render, values: dict, tmp: str, label: str, alloy_image: str):
    problems = []
    ctrl = r.controller
    pod = r.pod

    # images: only the Alloy image in the chart's own workload
    images = {c["image"] for c in pod.get("containers", []) + pod.get("initContainers", [])}
    alloy_image = r.container()["image"]
    if images != {alloy_image} or "alloy" not in alloy_image or alloy_image.endswith(":latest"):
        problems.append(f"unexpected images {images}")
    all_images = set()
    for d in r.docs:
        spec = d.get("spec", {}) or {}
        tpl = (spec.get("template") or {}).get("spec") or {}
        for c in tpl.get("containers", []) + tpl.get("initContainers", []):
            all_images.add(c["image"])
    if all_images - {alloy_image}:
        problems.append(f"hidden extra images {all_images - {alloy_image}}")

    # volume mounts reference existing volumes
    vols = {v["name"] for v in pod.get("volumes", [])}
    vct = {v["metadata"]["name"] for v in ctrl["spec"].get("volumeClaimTemplates", [])}
    for c in pod["containers"] + pod.get("initContainers", []):
        for m in c.get("volumeMounts", []):
            if m["name"] not in vols | vct:
                problems.append(f"mount {m['name']} has no volume")
    if len(vols) != len(pod.get("volumes", [])):
        problems.append("duplicate volume names")

    # Secret references: chart-created or declared existing
    created = {s["metadata"]["name"] for s in r.kind("Secret")}
    referenced = set()
    for c in pod["containers"]:
        for e in c.get("env", []):
            ref = (e.get("valueFrom") or {}).get("secretKeyRef")
            if ref:
                referenced.add(ref["name"])
    for v in pod.get("volumes", []):
        if "secret" in v:
            referenced.add(v["secret"]["secretName"])
        for src in (v.get("projected") or {}).get("sources", []):
            if "secret" in src:
                referenced.add(src["secret"]["name"])
    text = yaml.safe_dump(values)
    for name in referenced - created:
        if name not in text:
            problems.append(f"Secret {name} is neither created nor declared in values")

    # RBAC hygiene
    for kind in ("Role", "ClusterRole"):
        for rule in r.rules(kind):
            if "*" in rule.get("verbs", []) or "*" in rule.get("resources", []) or "*" in rule.get("apiGroups", []):
                problems.append(f"wildcard in {kind}")
            if set(rule.get("resources", [])) & {"secrets", "configmaps"} and not values.get("rbac", {}).get("extraRules"):
                problems.append(f"{kind} grants Secret/ConfigMap access")
    scope = (values.get("rbac") or {}).get("scope", "namespace")
    if scope != "cluster" and r.kind("ClusterRoleBinding"):
        problems.append("ClusterRoleBinding outside cluster scope")
    sa_name = pod["serviceAccountName"]
    for rb in r.kind("RoleBinding") + r.kind("ClusterRoleBinding"):
        for s in rb["subjects"]:
            if s["name"] != sa_name or s["namespace"] != ctrl["metadata"]["namespace"]:
                problems.append(f"{rb['kind']} {rb['metadata']['name']} binds wrong subject {s}")

    # token mounting
    has_rules = bool(r.rules("Role") or r.rules("ClusterRole") or r.kind("RoleBinding"))
    if has_rules and not pod["automountServiceAccountToken"]:
        problems.append("RBAC rules exist but token is not mounted")
    if (values.get("rbac") or {}).get("mode", "auto") == "auto" and not has_rules \
            and pod["automountServiceAccountToken"] and not values.get("serviceAccount", {}).get("automountToken") is True:
        problems.append("token mounted although no API access is needed")

    # Service ports == container ports
    svc = [s for s in r.kind("Service") if s["spec"].get("clusterIP") != "None"
           and s["metadata"].get("labels", {}).get("app.kubernetes.io/name") == "alloy"]
    cports = {p["name"] for p in r.container()["ports"]}
    for s in svc:
        sports = {p["name"] for p in s["spec"]["ports"]}
        if sports != cports:
            problems.append(f"service ports {sports} != container ports {cports}")

    # security defaults
    sc = r.container()["securityContext"]
    if sc.get("privileged") or sc.get("allowPrivilegeEscalation") is not False:
        problems.append("container may escalate privileges")
    if pod.get("hostPID"):
        problems.append("hostPID enabled")
    if pod.get("hostNetwork") and not (values.get("host") or {}).get("hostAccess", {}).get("hostNetwork"):
        problems.append("hostNetwork enabled without approval")
    host_paths = [v for v in pod.get("volumes", []) if "hostPath" in v]
    approved_host = (values.get("host") or {}).get("hostAccess", {}).get("enabled") \
        or (values.get("logs") or {}).get("hostAccess", {}).get("enabled") \
        or (values.get("persistence") or {}).get("hostPath")
    if host_paths and not approved_host:
        problems.append("hostPath volume without approval")

    # generated Alloy config
    cfg = r.config
    if re.search(r'\bcluster\s*=\s*""', cfg):
        problems.append("empty cluster label")
    comps = COMPONENT_RE.findall(cfg)
    seen = set()
    for comp in comps:
        if comp in seen:
            problems.append(f"duplicate component {comp[0]} \"{comp[1]}\"")
        seen.add(comp)
    cfg_path = os.path.join(tmp, f"{label}.alloy")
    with open(cfg_path, "w") as fh:
        fh.write(cfg)
    p = run(["alloy", "fmt", cfg_path])
    if p.returncode != 0:
        problems.append(f"alloy fmt: {p.stderr.strip()[:400]}")
    p = run(["alloy", "validate", cfg_path,
             f"--stability.level={(values.get('alloy') or {}).get('stabilityLevel', 'generally-available')}"])
    if p.returncode != 0:
        problems.append(f"alloy validate: {p.stderr.strip()[:600]}")
    return problems


# ----------------------------------------------------------------------------
# scenarios: (name, values, assertion function)
# ----------------------------------------------------------------------------
MIMIR = {"url": "https://mimir.example.com/api/v1/push"}
LOKI = {"url": "https://loki.example.com/loki/api/v1/push"}
TEMPO = {"endpoint": "tempo.example.com:4317"}


def a_metrics_minimal(r):
    roles = r.kind("Role")
    assert len(roles) == 1 and roles[0]["metadata"]["namespace"] == "observability"
    assert r.rules("Role") == [{"apiGroups": [""], "resources": ["pods"], "verbs": ["get", "list", "watch"]}]
    assert not r.kind("ClusterRole")
    assert 'names = ["observability"]' in r.config
    assert "loki.write" not in r.config and "otelcol" not in r.config


def a_logs_minimal(r):
    res = {x["resources"][0]: x["verbs"] for x in r.rules("Role")}
    assert res == {"pods": ["get", "list", "watch"], "pods/log": ["get"]}, res
    assert "loki.source.kubernetes \"pods\"" in r.config
    assert "prometheus.remote_write" not in r.config


def a_traces_minimal(r):
    assert not r.kind("Role") and not r.kind("RoleBinding") and not r.kind("ClusterRole")
    assert r.pod["automountServiceAccountToken"] is False
    ports = {p["name"] for p in r.container()["ports"]}
    assert ports == {"http-metrics", "otlp-grpc", "otlp-http"}, ports
    cfg = r.config
    # valid processor order
    order = [cfg.index(x) for x in ("memory_limiter \"default\"", "transform \"spans\"", "batch \"default\"", "otelcol.exporter.otlp \"tempo\"")]
    assert order == sorted(order)
    assert "traces = [otelcol.processor.memory_limiter.default.input]" in cfg
    assert "discovery.kubernetes" not in cfg


def a_combined(r):
    cfg = r.config
    assert 'cluster = "example-cluster"' in cfg.replace("  ", " ") or '"cluster" = "example-cluster"' in cfg
    assert "metrics = [otelcol.processor.memory_limiter.default.input]" in cfg
    assert "logs    = [" not in cfg  # sanity: generated by template, not hand-written
    assert "otelcol.exporter.prometheus \"mimir\"" in cfg and "otelcol.exporter.loki \"loki\"" in cfg
    assert cfg.count("otelcol.receiver.otlp") == 1, "exactly one shared OTLP receiver"
    res = {x["resources"][0] for x in r.rules("Role")}
    assert res == {"pods", "pods/log", "events"}, res


def a_selected(r):
    roles = r.kind("Role")
    assert sorted(x["metadata"]["namespace"] for x in roles) == ["backend", "frontend"]
    rbs = r.kind("RoleBinding")
    assert sorted(x["metadata"]["namespace"] for x in rbs) == ["backend", "frontend"]
    for rb in rbs:
        assert rb["subjects"][0]["namespace"] == "observability"
        assert rb["metadata"]["name"] == "test-alloy-observability"
    assert 'names = ["frontend", "backend"]' in r.config
    assert not r.kind("ClusterRoleBinding")


def a_selected_shared(r):
    assert not r.kind("Role")
    cr = r.one("ClusterRole")
    assert not r.kind("ClusterRoleBinding")
    for rb in r.kind("RoleBinding"):
        assert rb["roleRef"] == {"apiGroup": "rbac.authorization.k8s.io", "kind": "ClusterRole", "name": cr["metadata"]["name"]}


def a_existing_clusterrole(r):
    assert not r.kind("Role") and not r.kind("ClusterRole")
    rb = r.one("RoleBinding")
    assert rb["roleRef"]["name"] == "view-pods"


def a_cluster(r):
    cr = r.one("ClusterRole")
    crb = r.one("ClusterRoleBinding")
    assert cr["metadata"]["name"] == "test-alloy-observability" == crb["metadata"]["name"]
    res = {x["resources"][0]: x["verbs"] for x in cr["rules"]}
    assert res["nodes"] == ["get", "list", "watch"] and res["nodes/metrics"] == ["get"]
    assert "nodes/proxy" not in res
    assert "namespaces {" not in r.config
    assert "clustering {" in r.config


def a_node_proxy(r):
    res = {x["resources"][0] for x in r.one("ClusterRole")["rules"]}
    assert "nodes/proxy" in res and "nodes/metrics" not in res
    assert "/api/v1/nodes/${1}/proxy/metrics" in r.config


def a_otlp_no_api(r):
    assert not r.kind("Role") and r.pod["automountServiceAccountToken"] is False


def a_static_ns(r):
    assert 'set(attributes[\\"k8s.namespace.name\\"], \\"payments\\") where attributes[\\"k8s.namespace.name\\"] == nil' in r.config


def a_k8s_attrs(r):
    res = {x["resources"][0] for x in r.rules("Role")}
    assert res == {"pods", "replicasets"}, res
    assert 'namespace = "observability"' in r.config


def a_events_only(r):
    res = {x["resources"][0] for x in r.rules("Role")}
    assert res == {"events"}, res
    assert "loki.source.kubernetes_events" in r.config and "loki.source.kubernetes \"" not in r.config


def a_files(r):
    assert r.controller["kind"] == "DaemonSet"
    hp = {v["name"]: v["hostPath"]["path"] for v in r.pod["volumes"] if "hostPath" in v}
    assert hp == {"host-logs": "/var/log"}, hp
    m = next(m for m in r.container()["volumeMounts"] if m["name"] == "host-logs")
    assert m["readOnly"] is True
    assert 'field = "spec.nodeName=" + sys.env("NODE_NAME")' in r.config
    assert "stage.cri" in r.config
    assert not any("pods/log" in x["resources"] for x in r.rules("Role"))


def a_host(r):
    assert r.controller["kind"] == "DaemonSet"
    assert r.pod.get("hostNetwork") is True
    assert not r.kind("Role") and r.pod["automountServiceAccountToken"] is False
    for v in r.pod["volumes"]:
        if "hostPath" in v:
            m = next(m for m in r.container()["volumeMounts"] if m["name"] == v["name"])
            assert m["readOnly"] is True
    assert '"netdev"' in r.config


def a_blackbox(r):
    assert re.search(r'module\s*=\s*"http_2xx"', r.config) and "dns_0" in r.config
    assert "prometheus.exporter.blackbox" in r.config


def a_ksm_bundled(r):
    svc = [s for s in r.kind("Service") if s["metadata"].get("labels", {}).get("test-fixture")]
    assert len(svc) == 1
    name = svc[0]["metadata"]["name"]
    assert name == "test-kube-state-metrics", name
    assert f'"{name}.observability.svc:8080"' in r.config


def a_ksm_existing(r):
    assert not [s for s in r.kind("Service") if s["metadata"].get("labels", {}).get("test-fixture")]
    assert "kube-state-metrics.monitoring.svc:8080" in r.config


def a_existing_sa(r):
    assert not r.kind("ServiceAccount") and not r.kind("Role")
    assert r.pod["serviceAccountName"] == "example-alloy"
    assert r.pod["automountServiceAccountToken"] is True


def a_existing_secrets(r):
    assert not r.kind("Secret")
    env = {e["name"]: e["valueFrom"]["secretKeyRef"] for e in r.container()["env"] if "valueFrom" in e and "secretKeyRef" in e["valueFrom"]}
    assert env["MIMIR_AUTH_USERNAME"] == {"name": "example-mimir-credentials", "key": "username"}
    assert env["LOKI_AUTH_TOKEN"]["name"] == "example-loki-token"
    assert env["LOKI_HEADER_0"] == {"name": "example-loki-api-key", "key": "api-key"}
    cfg = r.config
    assert 'ca_file = "/etc/alloy/certs/mimir/ca.crt"' in cfg and 'ca_file = "/etc/alloy/certs/loki/ca.crt"' in cfg
    assert '"X-Api-Key" = sys.env("LOKI_HEADER_0")' in cfg
    assert "cert_file" not in cfg, "CA only: no client cert attributes"


def a_generated_secrets(r):
    names = {s["metadata"]["name"] for s in r.kind("Secret")}
    assert names == {"test-alloy-mimir-tls", "test-alloy-mimir-auth"}, names
    tls = r.one("Secret", "test-alloy-mimir-tls")
    assert set(tls["data"]) == {"ca.crt"}, "CA only"
    ann = r.controller["spec"]["template"]["metadata"]["annotations"]
    assert "checksum/secrets" in ann


def a_ca_only(r):
    vol = next(v for v in r.pod["volumes"] if v["name"] == "certs-mimir")
    srcs = vol["projected"]["sources"]
    assert len(srcs) == 1 and srcs[0]["configMap"]["name"] == "shared-ca"
    assert "cert_file" not in r.config


def a_ca_override(r):
    vol = next(v for v in r.pod["volumes"] if v["name"] == "certs-loki")
    assert vol["projected"]["sources"][0]["secret"]["name"] == "loki-ca"
    vol = next(v for v in r.pod["volumes"] if v["name"] == "certs-mimir")
    assert vol["projected"]["sources"][0]["secret"]["name"] == "shared-ca"


def a_mtls(r):
    cfg = r.config
    assert 'cert_file = "/etc/alloy/certs/mimir/tls.crt"' in cfg
    assert 'cert_file = "/etc/alloy/certs/tempo/tls.crt"' in cfg
    assert 'client_ca_file = "/etc/alloy/certs/otlp/ca.crt"' in cfg
    vol = next(v for v in r.pod["volumes"] if v["name"] == "certs-mimir")
    assert [s for s in vol["projected"]["sources"] if "secret" in s and s["secret"]["name"] == "example-mimir-client-cert"]
    vol = next(v for v in r.pod["volumes"] if v["name"] == "certs-tempo")
    names = [s["secret"]["name"] for s in vol["projected"]["sources"]]
    assert "example-mimir-client-cert" not in names, "client certs must not be inherited"


def a_extra_secrets(r):
    names = sorted(s["metadata"]["name"] for s in r.kind("Secret"))
    assert names == ["one", "three", "two"], names
    assert r.one("Secret", "two")["immutable"] is True


def a_deployment(r):
    assert r.controller["kind"] == "Deployment"


def a_daemonset(r):
    assert r.controller["kind"] == "DaemonSet" and "replicas" not in r.controller["spec"]


def a_statefulset(r):
    c = r.controller
    assert c["kind"] == "StatefulSet" and c["spec"]["serviceName"] == "test-alloy-headless"
    assert c["spec"]["volumeClaimTemplates"][0]["metadata"]["name"] == "storage"
    assert r.one("Service", "test-alloy-headless")["spec"]["clusterIP"] == "None"


def a_persistence_deploy(r):
    pvc = r.one("PersistentVolumeClaim")
    vol = next(v for v in r.pod["volumes"] if v["name"] == "storage")
    assert vol["persistentVolumeClaim"]["claimName"] == pvc["metadata"]["name"]


def a_clustering(r):
    args = r.container()["args"]
    assert "--cluster.enabled=true" in args
    assert any(a.startswith("--cluster.join-addresses=test-alloy-cluster.observability.svc") for a in args)
    assert r.one("Service", "test-alloy-cluster")["spec"]["clusterIP"] == "None"
    assert r.config.count("clustering {") >= 2
    assert r.one("PodDisruptionBudget")


def a_openshift(r):
    sc = r.container()["securityContext"]
    assert "runAsUser" not in sc and "runAsGroup" not in sc
    assert "fsGroup" not in r.pod["securityContext"]
    route = r.one("Route")
    assert route["spec"]["port"]["targetPort"] == "otlp-http"


def a_airgapped(r):
    img = r.container()["image"]
    assert img == "registry.example.local/mirror/grafana/alloy:v1.22.0", img
    assert r.pod["imagePullSecrets"] == [{"name": "example-registry"}]
    env = {e["name"]: e.get("value") for e in r.container()["env"]}
    assert env["HTTPS_PROXY"] == "http://proxy.example.local:3128"
    assert "proxy_from_environment = true" in r.config
    assert "--disable-reporting" in r.container()["args"]


def a_digest(r):
    assert r.container()["image"] == "registry.example.local/a/b/alloy:v1.22.0@sha256:" + "0" * 64


def a_netpol(r):
    np = r.one("NetworkPolicy")
    assert "Egress" in np["spec"]["policyTypes"]
    ports = [p["port"] for rule in np["spec"]["egress"] for p in rule.get("ports", [])]
    assert 53 in ports


def a_no_ingress_mgmt(r):
    ing = r.one("Ingress")
    assert ing["spec"]["rules"][0]["http"]["paths"][0]["backend"]["service"]["port"]["name"] == "otlp-http"


def a_manual_rbac(r):
    assert not r.kind("Role") and not r.kind("RoleBinding")
    assert r.pod["automountServiceAccountToken"] is True


def a_tail(r):
    assert "otelcol.processor.tail_sampling" in r.config


def a_monitors(r):
    res = {x["resources"][0] for x in r.rules("Role")}
    assert {"servicemonitors", "podmonitors"} <= res
    assert 'namespaces = ["observability"]' in r.config


def a_multi_release(r):
    pass  # handled in collision test


SCENARIOS = [
    ("01 minimal metrics", {"metrics": {"enabled": True}, "mimir": MIMIR}, a_metrics_minimal),
    ("02 minimal logs", {"logs": {"enabled": True}, "loki": LOKI}, a_logs_minimal),
    ("03 minimal traces", {"traces": {"enabled": True}, "tempo": TEMPO}, a_traces_minimal),
    ("04 combined", "examples/combined-telemetry.yaml", a_combined),
    ("05 namespace scope", "examples/namespace-monitoring.yaml", None),
    ("06 selected namespaces", "examples/multi-namespace.yaml", a_selected),
    ("06b selected namespaces shared ClusterRole",
     {"rbac": {"scope": "selectedNamespaces", "namespaces": ["a", "b"], "useSharedClusterRole": True},
      "logs": {"enabled": True}, "loki": LOKI}, a_selected_shared),
    ("06c existing ClusterRole bound per namespace",
     {"rbac": {"existingClusterRole": "view-pods"}, "logs": {"enabled": True}, "loki": LOKI}, a_existing_clusterrole),
    ("07 cluster-wide", "examples/cluster-monitoring.yaml", a_cluster),
    ("07b kubelet via API server proxy",
     {"rbac": {"scope": "cluster", "allowClusterResources": True, "allowNodeProxy": True},
      "metrics": {"enabled": True, "kubelet": {"enabled": True, "accessMode": "apiserverProxy"}}, "mimir": MIMIR}, a_node_proxy),
    ("08 OTLP without API permissions",
     {"metrics": {"enabled": True, "otlp": {"enabled": True}, "selfMonitoring": {"enabled": False},
                  "annotationDiscovery": {"enabled": False}}, "mimir": MIMIR}, a_otlp_no_api),
    ("09 static namespace enrichment",
     {"traces": {"enabled": True, "namespace": {"mode": "static", "value": "payments"}}, "tempo": TEMPO}, a_static_ns),
    ("10 kubernetes metadata enrichment",
     {"traces": {"enabled": True, "kubernetesAttributes": {"enabled": True}, "namespace": {"mode": "kubernetes"}}, "tempo": TEMPO}, a_k8s_attrs),
    ("11 events only", "examples/events-only.yaml", a_events_only),
    ("12 API pod logs", "examples/logs-only.yaml", a_logs_minimal),
    ("13 filesystem pod logs", "examples/daemonset.yaml", a_files),
    ("13b journal + custom files",
     {"controller": {"type": "daemonset"}, "logs": {"enabled": True, "pods": {"enabled": False}, "journal": {"enabled": True},
                                                    "files": {"enabled": True, "paths": ["/var/log/messages"]},
                                                    "hostAccess": {"enabled": True}}, "loki": LOKI}, None),
    ("13c syslog receiver",
     {"logs": {"enabled": True, "pods": {"enabled": False}, "syslog": {"enabled": True}}, "loki": LOKI}, None),
    ("13d all log processing",
     {"logs": {"enabled": True, "processing": {"json": {"enabled": True, "timestampField": "time"}, "multiline": {"enabled": True},
                                               "dropDebug": {"enabled": True}, "maskSensitiveData": {"enabled": True},
                                               "traceCorrelation": {"enabled": True}},
               "excludeContainers": ["istio-proxy"], "excludePods": ["debug-.*"]}, "loki": LOKI}, None),
    ("14 host monitoring", "examples/host-monitoring.yaml", a_host),
    ("15 blackbox", "examples/blackbox-monitoring.yaml", a_blackbox),
    ("16 existing kube-state-metrics", "examples/existing-kube-state-metrics.yaml", a_ksm_existing),
    ("17 bundled kube-state-metrics", "examples/bundled-kube-state-metrics.yaml", a_ksm_bundled),
    ("18 existing ServiceAccount", "examples/existing-rbac.yaml", a_existing_sa),
    ("19 externally managed RBAC (disabled)",
     {"rbac": {"mode": "disabled"}, "logs": {"enabled": True}, "loki": LOKI}, a_manual_rbac),
    ("20 existing TLS Secrets", "examples/existing-secrets.yaml", a_existing_secrets),
    ("21 generated Secrets", "examples/generated-secrets.yaml", a_generated_secrets),
    ("22 CA-only (shared CA ConfigMap)",
     {"global": {"tls": {"caConfigMap": {"name": "shared-ca"}}}, "metrics": {"enabled": True}, "mimir": MIMIR}, a_ca_only),
    ("22b destination CA override",
     {"global": {"tls": {"caSecret": {"name": "shared-ca"}}}, "metrics": {"enabled": True}, "logs": {"enabled": True},
      "mimir": MIMIR, "loki": dict(LOKI, tls={"caSecret": {"name": "loki-ca"}})}, a_ca_override),
    ("23 mutual TLS", "examples/mutual-tls.yaml", a_mtls),
    ("24 multiple extra Secrets",
     {"extraSecrets": {"one": {"stringData": {"a": "b"}}, "two": {"immutable": True, "data": {"x": "eQ=="}},
                       "three": {"type": "kubernetes.io/tls", "stringData": {"tls.crt": "c", "tls.key": "k"}}},
      "traces": {"enabled": True}, "tempo": TEMPO}, a_extra_secrets),
    ("25 deployment", "examples/metrics-only.yaml", a_deployment),
    ("26 daemonset", {"controller": {"type": "daemonset"}, "logs": {"enabled": True}, "loki": LOKI}, a_daemonset),
    ("27 statefulset", "examples/statefulset.yaml", a_statefulset),
    ("28 persistent storage (deployment)",
     {"persistence": {"enabled": True}, "metrics": {"enabled": True}, "mimir": MIMIR}, a_persistence_deploy),
    ("29 clustering", "examples/clustering.yaml", a_clustering),
    ("30 OpenShift restricted", "examples/openshift.yaml", a_openshift),
    ("31 air-gapped", "examples/air-gapped.yaml", a_airgapped),
    ("31b image digest + path segments",
     {"image": {"registry": "registry.example.local/a/b", "repository": "alloy", "digest": "sha256:" + "0" * 64},
      "traces": {"enabled": True}, "tempo": TEMPO}, a_digest),
    ("33 full monitoring", "examples/full-monitoring.yaml", None),
    ("34 network policy with egress",
     {"networkPolicy": {"enabled": True, "egress": [{"to": [{"ipBlock": {"cidr": "10.0.0.0/8"}}]}],
                        "kubeApi": {"cidrs": ["10.96.0.1/32"]}},
      "logs": {"enabled": True}, "loki": LOKI}, a_netpol),
    ("35 ingress exposes OTLP only",
     {"ingress": {"enabled": True, "hosts": [{"host": "otlp.example.com"}]}, "traces": {"enabled": True}, "tempo": TEMPO}, a_no_ingress_mgmt),
    ("36 tail sampling single replica",
     {"traces": {"enabled": True, "tailSampling": {"enabled": True}}, "tempo": TEMPO}, a_tail),
    ("37 ServiceMonitor/PodMonitor (CRD check off)",
     {"metrics": {"enabled": True, "serviceMonitor": {"enabled": True}, "podMonitor": {"enabled": True}, "operatorCrdCheck": False},
      "mimir": MIMIR}, a_monitors),
    ("38 tempo over HTTP with basic auth + tenant",
     {"global": {"tenantId": "t1"}, "traces": {"enabled": True},
      "tempo": {"endpoint": "https://tempo.example.com:4318", "protocol": "http",
                "auth": {"type": "basic", "username": "u", "password": "p"}}}, None),
    ("39 everything disabled renders a valid idle agent", {}, None),
]

NEGATIVE = [
    ("missing mimir url", {"metrics": {"enabled": True}}, "mimir.url"),
    ("missing loki url", {"logs": {"enabled": True}}, "loki.url"),
    ("missing tempo endpoint", {"traces": {"enabled": True}}, "tempo.endpoint"),
    ("invalid controller", {"controller": {"type": "cronjob"}}, "controller.type"),
    ("kubelet in namespace scope", {"metrics": {"enabled": True, "kubelet": {"enabled": True}}, "mimir": MIMIR}, "rbac.scope=cluster"),
    ("node proxy without approval",
     {"rbac": {"scope": "cluster", "allowClusterResources": True},
      "metrics": {"enabled": True, "kubelet": {"enabled": True, "accessMode": "apiserverProxy"}}, "mimir": MIMIR}, "allowNodeProxy"),
    ("selectedNamespaces without namespaces", {"rbac": {"scope": "selectedNamespaces"}}, "rbac.namespaces"),
    ("cert without key",
     {"metrics": {"enabled": True}, "mimir": dict(MIMIR, tls={"secret": {"create": True, "cert": "x"}})}, "private key"),
    ("existing secret key without cert",
     {"metrics": {"enabled": True}, "mimir": dict(MIMIR, tls={"secret": {"name": "s", "keys": {"cert": "", "key": "tls.key"}}})}, "client certificate"),
    ("basic auth without credentials",
     {"metrics": {"enabled": True}, "mimir": dict(MIMIR, auth={"type": "basic"})}, "basic auth"),
    ("events on daemonset",
     {"controller": {"type": "daemonset"}, "logs": {"enabled": True, "events": {"enabled": True}}, "loki": LOKI}, "logs.events"),
    ("events with replicas",
     {"controller": {"replicas": 2}, "clustering": {"enabled": True},
      "logs": {"enabled": True, "pods": {"enabled": False}, "events": {"enabled": True}}, "loki": LOKI}, "does not support clustering"),
    ("replicas without clustering", {"controller": {"replicas": 2}, "metrics": {"enabled": True}, "mimir": MIMIR}, "clustering.enabled=true"),
    ("file logs without host access",
     {"controller": {"type": "daemonset"}, "logs": {"enabled": True, "pods": {"mode": "files"}}, "loki": LOKI}, "logs.hostAccess.enabled"),
    ("file logs on deployment",
     {"logs": {"enabled": True, "pods": {"mode": "files"}, "hostAccess": {"enabled": True}}, "loki": LOKI}, "requires daemonset"),
    ("custom file outside root",
     {"controller": {"type": "daemonset"}, "logs": {"enabled": True, "pods": {"enabled": False}, "files": {"enabled": True, "paths": ["/etc/x.log"]},
                                                    "hostAccess": {"enabled": True}}, "loki": LOKI}, "rootPath"),
    ("missing custom file paths",
     {"controller": {"type": "daemonset"}, "logs": {"enabled": True, "files": {"enabled": True}, "hostAccess": {"enabled": True}}, "loki": LOKI}, "logs.files.paths"),
    ("host without daemonset", {"host": {"enabled": True, "hostAccess": {"enabled": True}}, "mimir": MIMIR}, "daemonset"),
    ("host without host access", {"controller": {"type": "daemonset"}, "host": {"enabled": True}, "mimir": MIMIR}, "host.hostAccess.enabled"),
    ("host network without hostNetwork",
     {"controller": {"type": "daemonset"}, "host": {"enabled": True, "network": True, "hostAccess": {"enabled": True}}, "mimir": MIMIR}, "hostNetwork"),
    ("blackbox without targets", {"metrics": {"enabled": True, "blackbox": {"enabled": True}}, "mimir": MIMIR}, "metrics.blackbox"),
    ("static targets empty", {"metrics": {"enabled": True, "staticTargets": {"enabled": True}}, "mimir": MIMIR}, "metrics.staticTargets.targets"),
    ("pod discovery without selector", {"metrics": {"enabled": True, "podDiscovery": {"enabled": True}}, "mimir": MIMIR}, "labelSelector"),
    ("ksm without metrics", {"kubeStateMetrics": {"enabled": True}}, "kubeStateMetrics.enabled"),
    ("servicemonitor without CRDs", {"metrics": {"enabled": True, "serviceMonitor": {"enabled": True}}, "mimir": MIMIR}, "monitoring.coreos.com/v1"),
    ("sampling percentage > 100", {"traces": {"enabled": True, "sampling": {"enabled": True, "percentage": 150}}, "tempo": TEMPO}, "percentage"),
    ("tail sampling with replicas",
     {"controller": {"replicas": 2}, "clustering": {"enabled": True}, "traces": {"enabled": True, "tailSampling": {"enabled": True}}, "tempo": TEMPO}, "traces.tailSampling"),
    ("k8sattributes with several namespaces",
     {"rbac": {"scope": "selectedNamespaces", "namespaces": ["a", "b"]}, "traces": {"enabled": True, "kubernetesAttributes": {"enabled": True}}, "tempo": TEMPO}, "one namespace"),
    ("static namespace without value", {"traces": {"enabled": True, "namespace": {"mode": "static"}}, "tempo": TEMPO}, "traces.namespace.value"),
    ("port conflict", {"traces": {"enabled": True}, "otlp": {"grpc": {"port": 12345}}, "tempo": TEMPO}, "already used"),
    ("ingress on management port",
     {"ingress": {"enabled": True, "port": "http-metrics"}, "traces": {"enabled": True}, "tempo": TEMPO}, "management endpoint"),
    ("persistence with deployment replicas",
     {"persistence": {"enabled": True}, "controller": {"replicas": 2}, "clustering": {"enabled": True}, "metrics": {"enabled": True}, "mimir": MIMIR}, "statefulset"),
    ("daemonset persistence without hostPath",
     {"persistence": {"enabled": True}, "controller": {"type": "daemonset"}, "logs": {"enabled": True}, "loki": LOKI}, "persistence.hostPath"),
    ("clustering with daemonset", {"clustering": {"enabled": True}, "controller": {"type": "daemonset"}}, "clustering.enabled"),
    ("blackbox on daemonset",
     {"controller": {"type": "daemonset"}, "metrics": {"enabled": True, "blackbox": {"enabled": True, "tcp": {"targets": ["a:1"]}}}, "mimir": MIMIR}, "once per node"),
    ("required cluster name", {"global": {"requireClusterName": True}}, "global.clusterName"),
    ("extra secret collides with generated",
     {"extraSecrets": {"test-alloy-mimir-auth": {"stringData": {"a": "b"}}}, "metrics": {"enabled": True},
      "mimir": dict(MIMIR, auth={"type": "bearer", "token": "t"})}, "collides"),
    ("schema: unknown top-level key", {"metrcs": {"enabled": True}}, "metrcs"),
    ("schema: invalid rbac scope", {"rbac": {"scope": "everything"}}, "scope"),
    ("schema: latest tag", {"image": {"tag": "latest"}}, "tag"),
    ("invalid scrape interval", {"metrics": {"enabled": True, "scrapeInterval": "30 seconds"}, "mimir": MIMIR}, "metrics.scrapeInterval"),
    ("otlp tls without secret", {"traces": {"enabled": True}, "tempo": TEMPO, "otlp": {"tls": {"enabled": True}}}, "otlp.tls.secret.name"),
]


def prepare_chart(tmp):
    chart = os.path.join(tmp, "alloy")
    shutil.copytree(CHART_DIR, chart, ignore=shutil.ignore_patterns("tests", "charts", ".git"))
    os.makedirs(os.path.join(chart, "charts"))
    shutil.copytree(FIXTURE, os.path.join(chart, "charts", "kube-state-metrics"))
    return chart


def alloy_image(chart):
    with open(os.path.join(chart, "Chart.yaml")) as fh:
        app = yaml.safe_load(fh)["appVersion"]
    return f"docker.io/grafana/alloy:{app}"


def load_values(spec):
    if isinstance(spec, str):
        with open(os.path.join(CHART_DIR, spec)) as fh:
            return yaml.safe_load(fh) or {}
    return spec


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-k", default="", help="only run tests whose name contains this")
    ap.add_argument("--keep", action="store_true", help="keep the temporary directory")
    args = ap.parse_args()

    for tool in ("helm", "alloy"):
        if not shutil.which(tool):
            sys.exit(f"{tool} not found on PATH")
    tmp = tempfile.mkdtemp(prefix="alloy-chart-tests-")
    chart = prepare_chart(tmp)
    image = alloy_image(chart)

    # helm lint
    if "lint" in "lint" + args.k or not args.k:
        p = run(["helm", "lint", chart, "--kube-version", KUBE_VERSION,
                 "-f", os.path.join(CHART_DIR, "examples", "full-monitoring.yaml")])
        record("helm lint", p.returncode == 0, p.stdout + p.stderr)

    # examples: each must render and validate
    examples_dir = os.path.join(CHART_DIR, "examples")
    for ex in sorted(os.listdir(examples_dir)):
        name = f"example {ex}"
        if args.k and args.k not in name:
            continue
        values = load_values(f"examples/{ex}")
        p = helm_template(chart, [os.path.join(examples_dir, ex)])
        if p.returncode != 0:
            record(name, False, p.stderr.strip()[-800:])
            continue
        problems = check_invariants(Render(p.stdout), values, tmp, re.sub(r"\W", "_", name), image)
        record(name, not problems, "; ".join(problems))

    # scenarios
    for name, spec, check in SCENARIOS:
        if args.k and args.k not in name:
            continue
        values = load_values(spec)
        vf = write_values(tmp, re.sub(r"\W", "_", name), values)
        p = helm_template(chart, [vf])
        if p.returncode != 0:
            record(f"scenario {name}", False, p.stderr.strip()[-800:])
            continue
        r = Render(p.stdout)
        problems = check_invariants(r, values, tmp, re.sub(r"\W", "_", name), image)
        if check:
            try:
                check(r)
            except AssertionError as e:
                problems.append(f"assertion: {e}")
            except Exception as e:  # noqa: BLE001
                problems.append(f"assertion error: {type(e).__name__}: {e}")
        # determinism
        p2 = helm_template(chart, [vf])
        if p2.stdout != p.stdout:
            problems.append("rendering is not deterministic")
        record(f"scenario {name}", not problems, "; ".join(problems))

    # negative tests
    for name, values, expect in NEGATIVE:
        full = f"negative {name}"
        if args.k and args.k not in full:
            continue
        vf = write_values(tmp, re.sub(r"\W", "_", full), values)
        p = helm_template(chart, [vf])
        ok = p.returncode != 0 and expect in (p.stderr + p.stdout)
        record(full, ok, f"rc={p.returncode} expected '{expect}' in: {(p.stderr or p.stdout).strip()[-500:]}")

    # disabled modules create nothing
    if not args.k or "disabled" in args.k:
        p = helm_template(chart)
        r = Render(p.stdout)
        kinds = sorted({d["kind"] for d in r.docs})
        ok = p.returncode == 0 and kinds == ["ConfigMap", "Deployment", "Service", "ServiceAccount"] \
            and r.pod["automountServiceAccountToken"] is False and "otelcol" not in r.config \
            and "prometheus." not in r.config and "loki." not in r.config
        record("disabled modules create no components, RBAC or Secrets", ok, f"kinds={kinds}")

    # multiple releases do not collide
    if not args.k or "collide" in args.k:
        vf = write_values(tmp, "collide", {"rbac": {"scope": "selectedNamespaces", "namespaces": ["shared"]},
                                           "logs": {"enabled": True}, "loki": LOKI})
        a = Render(helm_template(chart, [vf], release="same", namespace="team-a").stdout)
        b = Render(helm_template(chart, [vf], release="same", namespace="team-b").stdout)
        ka = {(d["kind"], d["metadata"].get("namespace"), d["metadata"]["name"]) for d in a.docs}
        kb = {(d["kind"], d["metadata"].get("namespace"), d["metadata"]["name"]) for d in b.docs}
        record("multiple releases do not collide", not (ka & kb), f"collisions: {ka & kb}")

    # kubeconform (optional)
    if shutil.which("kubeconform") and (not args.k or "kubeconform" in args.k):
        p = helm_template(chart, [os.path.join(examples_dir, "full-monitoring.yaml")])
        allr = p.stdout
        for ex in ("host-monitoring.yaml", "clustering.yaml", "mutual-tls.yaml", "multi-namespace.yaml",
                   "daemonset.yaml", "air-gapped.yaml", "generated-secrets.yaml"):
            allr += "\n---\n" + helm_template(chart, [os.path.join(examples_dir, ex)]).stdout
        path = os.path.join(tmp, "all.yaml")
        with open(path, "w") as fh:
            fh.write(allr)
        k = run(["kubeconform", "-strict", "-summary", "-ignore-missing-schemas",
                 "-kubernetes-version", KUBE_VERSION, path])
        record("kubeconform (Kubernetes schema validation)", k.returncode == 0, (k.stdout + k.stderr)[-800:])

    # offline packaging
    if not args.k or "offline" in args.k:
        pkg = os.path.join(tmp, "pkg")
        os.makedirs(pkg)
        p = run(["helm", "package", chart, "-d", pkg])
        ok = p.returncode == 0
        detail = p.stderr
        if ok:
            tgz = [f for f in os.listdir(pkg) if f.endswith(".tgz")][0]
            listing = run(["tar", "-tzf", os.path.join(pkg, tgz)]).stdout
            env = dict(os.environ, HTTP_PROXY="http://127.0.0.1:9", HTTPS_PROXY="http://127.0.0.1:9",
                       http_proxy="http://127.0.0.1:9", https_proxy="http://127.0.0.1:9",
                       HELM_REPOSITORY_CACHE=os.path.join(tmp, "empty-cache"))
            r = run(["helm", "template", "x", os.path.join(pkg, tgz), "--kube-version", KUBE_VERSION,
                     "-f", os.path.join(examples_dir, "bundled-kube-state-metrics.yaml")], env=env)
            ok = r.returncode == 0 and "alloy/tests/" not in listing and "alloy/charts/kube-state-metrics/" in listing
            detail = r.stderr + ("" if "alloy/tests/" not in listing else " tests/ was packaged")
        record("offline packaging: package renders with network disabled", ok, detail)

    passed = sum(1 for _, ok, _ in RESULTS if ok)
    failed = [n for n, ok, _ in RESULTS if not ok]
    print(f"\n{passed}/{len(RESULTS)} passed")
    if failed:
        print("FAILED:\n  " + "\n  ".join(failed))
    if args.keep:
        print(f"artifacts kept in {tmp}")
    else:
        shutil.rmtree(tmp, ignore_errors=True)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
