{{/*
=============================================================================
_validation.tpl - rendering-time validation that JSON Schema cannot express.

Every message starts with the values.yaml path to change. All checks are
static (no lookup), so offline and GitOps rendering behave the same.
=============================================================================
*/}}
{{- define "alloy.fail" -}}
{{- fail (printf "\n\n[alloy chart] %s\n" .) -}}
{{- end -}}

{{- define "alloy.validate" -}}
{{- $v := .Values -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- $c := $f.capabilities -}}
{{- $type := $v.controller.type -}}

{{- /* ---------------- controller ---------------- */ -}}
{{- if not (has $type (list "deployment" "daemonset" "statefulset")) -}}
{{- include "alloy.fail" (printf "controller.type: %q is not supported. Use deployment, daemonset or statefulset." $type) -}}
{{- end -}}
{{- if and $v.controller.singleNode (ne $type "daemonset") -}}
{{- include "alloy.fail" "controller.singleNode: only applies to controller.type=daemonset. A single-replica deployment/statefulset already collects cluster-wide targets once; host metrics need a daemonset." -}}
{{- end -}}

{{- /* ---------------- destinations ---------------- */ -}}
{{- if and $f.destinations.mimir (not $v.mimir.url) -}}
{{- include "alloy.fail" "mimir.url: required because metrics.enabled or host.enabled is true." -}}
{{- end -}}
{{- if and $f.destinations.loki (not $v.loki.url) -}}
{{- include "alloy.fail" "loki.url: required because logs.enabled is true." -}}
{{- end -}}
{{- if and $f.destinations.tempo (not $v.tempo.endpoint) -}}
{{- include "alloy.fail" "tempo.endpoint: required because traces.enabled is true." -}}
{{- end -}}
{{- if and $v.tempo.insecure (ne $v.tempo.protocol "grpc") -}}
{{- include "alloy.fail" "tempo.insecure: only applies to protocol=grpc. For HTTP use an http:// endpoint." -}}
{{- end -}}
{{- range $dest := list "mimir" "loki" "tempo" -}}
{{- if index $f.destinations $dest -}}
{{- include "alloy.validateDestination" (dict "root" $ "dest" $dest) -}}
{{- end -}}
{{- end -}}
{{- if and $v.global.requireClusterName (not $v.global.clusterName) -}}
{{- include "alloy.fail" "global.clusterName: required because global.requireClusterName is true." -}}
{{- end -}}

{{- /* ---------------- RBAC / scope ---------------- */ -}}
{{- $scope := $v.rbac.scope -}}
{{- if and (eq $scope "selectedNamespaces") (empty $v.rbac.namespaces) -}}
{{- include "alloy.fail" "rbac.namespaces: list at least one namespace when rbac.scope is selectedNamespaces." -}}
{{- end -}}
{{- if and (ne $scope "selectedNamespaces") (not (empty $v.rbac.namespaces)) -}}
{{- include "alloy.fail" "rbac.namespaces: only used with rbac.scope=selectedNamespaces. Remove it or change rbac.scope." -}}
{{- end -}}
{{- if $f.needsClusterApi -}}
{{- if or (ne $scope "cluster") (not $v.rbac.allowClusterResources) -}}
{{- include "alloy.fail" "metrics.kubelet / metrics.cadvisor: these read cluster-scoped Nodes. Set rbac.scope=cluster and rbac.allowClusterResources=true, or disable them (use host.enabled with a DaemonSet for node metrics without API access)." -}}
{{- end -}}
{{- if and (eq $v.metrics.kubelet.accessMode "apiserverProxy") (not $v.rbac.allowNodeProxy) -}}
{{- include "alloy.fail" "metrics.kubelet.accessMode=apiserverProxy needs the sensitive nodes/proxy permission. Set rbac.allowNodeProxy=true to approve it, or use accessMode=direct." -}}
{{- end -}}
{{- end -}}
{{- if and $v.rbac.allowNodeProxy (ne $scope "cluster") -}}
{{- include "alloy.fail" "rbac.allowNodeProxy: requires rbac.scope=cluster." -}}
{{- end -}}
{{- if and (not (empty $v.rbac.extraClusterRules)) (ne $scope "cluster") -}}
{{- include "alloy.fail" "rbac.extraClusterRules: cluster-scoped rules require rbac.scope=cluster." -}}
{{- end -}}
{{- if and $v.rbac.existingClusterRole (eq $scope "cluster") -}}
{{- include "alloy.fail" "rbac.existingClusterRole: only supported with namespace or selectedNamespaces scope (it is bound with RoleBindings)." -}}
{{- end -}}
{{- if and $c.k8sAttributes (gt (len $f.namespaces) 1) -}}
{{- include "alloy.fail" "traces.kubernetesAttributes: the k8sattributes processor can be restricted to one namespace only. With several rbac.namespaces use rbac.scope=cluster, or disable it and use traces.namespace.mode=static." -}}
{{- end -}}
{{- if and (eq $v.traces.namespace.mode "kubernetes") (not $c.k8sAttributes) $c.otlpTraces -}}
{{- include "alloy.fail" "traces.namespace.mode=kubernetes requires traces.kubernetesAttributes.enabled=true." -}}
{{- end -}}
{{- if and (eq $v.traces.namespace.mode "static") (not $v.traces.namespace.value) $f.otlpReceiver -}}
{{- include "alloy.fail" "traces.namespace.value: required when traces.namespace.mode=static." -}}
{{- end -}}
{{- if and (not $v.serviceAccount.create) (eq $v.rbac.mode "auto") (not $v.serviceAccount.name) -}}
{{- include "alloy.fail" "serviceAccount.name: set the existing ServiceAccount name when serviceAccount.create=false." -}}
{{- end -}}

{{- /* ---------------- metrics ---------------- */ -}}
{{- if and $v.kubeStateMetrics.enabled (not $v.metrics.enabled) -}}
{{- include "alloy.fail" "kubeStateMetrics.enabled: requires metrics.enabled=true (its metrics are sent through the Mimir pipeline)." -}}
{{- end -}}
{{- /*
Bundled kube-state-metrics also listed as a static target. Matches the address
of the bundled Service only (same Service name in the release namespace and
the same port), in any DNS spelling: <svc>, <svc>.<ns>, <svc>.<ns>.svc,
<svc>.<ns>.svc.<cluster domain>. Other kube-state-metrics instances, other
ports (e.g. its 8081 self-metrics) and job names are not treated as duplicates.
Targets given by IP address cannot be recognized.
*/ -}}
{{- if and $c.kubeStateMetrics $v.metrics.staticTargets.enabled -}}
{{- $svc := include "alloy.ksmServiceName" . | lower -}}
{{- $port := toString (int (dig "service" "port" 8080 $v.kubeStateMetrics)) -}}
{{- $hostRe := printf "^%s(\\.%s(\\.svc(\\..+)?)?)?\\.?$" (regexQuoteMeta $svc) (regexQuoteMeta (lower .Release.Namespace)) -}}
{{- range $v.metrics.staticTargets.targets -}}
{{- $addr := regexReplaceAll "/.*$" (regexReplaceAll "^[a-z][a-z0-9+.-]*://" (lower (toString .address)) "") "" -}}
{{- $host := regexReplaceAll ":[0-9]+$" $addr "" -}}
{{- $tport := regexFind "[0-9]+$" (regexFind ":[0-9]+$" $addr) -}}
{{- if and (regexMatch $hostRe $host) (eq $tport $port) -}}
{{- include "alloy.fail" (printf "metrics.staticTargets: target %q is the bundled kube-state-metrics Service, which kubeStateMetrics.enabled=true already scrapes. Remove the static target or disable kubeStateMetrics to avoid duplicate series." (toString .address)) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if and $c.podDiscovery (not $v.metrics.podDiscovery.labelSelector) -}}
{{- include "alloy.fail" "metrics.podDiscovery.labelSelector: required. Pods are never scraped without explicit selection." -}}
{{- end -}}
{{- if and $c.staticTargets (empty $v.metrics.staticTargets.targets) -}}
{{- include "alloy.fail" "metrics.staticTargets.targets: list at least one target." -}}
{{- end -}}
{{- if and $c.nodeExporter (empty $v.metrics.nodeExporter.targets) -}}
{{- include "alloy.fail" "metrics.nodeExporter.targets: list at least one host:port." -}}
{{- end -}}
{{- if $c.blackbox -}}
{{- $bb := $v.metrics.blackbox -}}
{{- if and (empty $bb.http.targets) (empty $bb.tcp.targets) (empty $bb.dns.targets) -}}
{{- include "alloy.fail" "metrics.blackbox: list at least one target in http.targets, tcp.targets or dns.targets." -}}
{{- end -}}
{{- range $bb.dns.targets -}}
{{- if or (not .server) (not .query) -}}
{{- include "alloy.fail" "metrics.blackbox.dns.targets: every entry needs server and query." -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if or $c.serviceMonitor $c.podMonitor -}}
{{- if and $v.metrics.operatorCrdCheck (not (.Capabilities.APIVersions.Has "monitoring.coreos.com/v1")) -}}
{{- include "alloy.fail" "metrics.serviceMonitor/podMonitor: the monitoring.coreos.com/v1 API (Prometheus Operator CRDs) was not found. Install the CRDs, pass --api-versions monitoring.coreos.com/v1 when rendering offline, or set metrics.operatorCrdCheck=false." -}}
{{- end -}}
{{- end -}}
{{- $durations := dict "metrics.scrapeInterval" $v.metrics.scrapeInterval "metrics.scrapeTimeout" $v.metrics.scrapeTimeout "metrics.blackbox.interval" $v.metrics.blackbox.interval "metrics.blackbox.timeout" $v.metrics.blackbox.timeout -}}
{{- range $path := keys $durations | sortAlpha -}}
{{- $val := toString (index $durations $path) -}}
{{- if not (regexMatch "^[0-9]+(ms|s|m|h)$" $val) -}}
{{- include "alloy.fail" (printf "%s: invalid duration %q (use e.g. 30s, 1m)." $path $val) -}}
{{- end -}}
{{- end -}}

{{- /* ---------------- logs ---------------- */ -}}
{{- if and $f.needsLogHostPath (not $v.logs.hostAccess.enabled) -}}
{{- include "alloy.fail" "logs.hostAccess.enabled: node-local log collection (logs.pods.mode=files, logs.journal, logs.files) reads host paths. Set logs.hostAccess.enabled=true to approve read-only hostPath mounts." -}}
{{- end -}}
{{- if and $f.needsLogHostPath (ne $type "daemonset") -}}
{{- include "alloy.fail" "controller.type: node-local log collection (logs.pods.mode=files, logs.journal, logs.files) requires daemonset." -}}
{{- end -}}
{{- if and $v.logs.enabled $v.logs.pods.enabled (not (has $v.logs.pods.mode (list "kubernetesApi" "files"))) -}}
{{- include "alloy.fail" (printf "logs.pods.mode: %q is not supported. Use kubernetesApi or files." $v.logs.pods.mode) -}}
{{- end -}}
{{- if $c.fileLogs -}}
{{- if empty $v.logs.files.paths -}}
{{- include "alloy.fail" "logs.files.paths: list at least one host path." -}}
{{- end -}}
{{- range $v.logs.files.paths -}}
{{- if not (hasPrefix (printf "%s/" (trimSuffix "/" $v.logs.hostAccess.rootPath)) .) -}}
{{- include "alloy.fail" (printf "logs.files.paths: %q must be under logs.hostAccess.rootPath (%s)." . $v.logs.hostAccess.rootPath) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if and $c.events $f.perNode -}}
{{- include "alloy.fail" "logs.events: Kubernetes Events would be collected once per node with a daemonset. Use deployment or statefulset with one replica (or a separate release), or set controller.singleNode=true on a single-node cluster." -}}
{{- end -}}
{{- if and $c.events $f.multiReplica -}}
{{- include "alloy.fail" "logs.events: loki.source.kubernetes_events does not support clustering; with controller.replicas > 1 every replica would send the same events. Use one replica or a separate single-replica release for events." -}}
{{- end -}}
{{- if and $c.syslog (not (has $v.logs.syslog.protocol (list "tcp" "udp"))) -}}
{{- include "alloy.fail" "logs.syslog.protocol: use tcp or udp." -}}
{{- end -}}

{{- /* ---------------- traces / OTLP ---------------- */ -}}
{{- if $f.otlpReceiver -}}
{{- if and (not $v.otlp.grpc.enabled) (not $v.otlp.http.enabled) -}}
{{- include "alloy.fail" "otlp.grpc.enabled / otlp.http.enabled: at least one OTLP protocol must be enabled." -}}
{{- end -}}
{{- if $v.otlp.tls.enabled -}}
{{- $s := $v.otlp.tls.secret -}}
{{- if $s.create -}}
{{- if or (not $s.cert) (not $s.key) -}}
{{- include "alloy.fail" "otlp.tls.secret: cert and key are both required when create=true." -}}
{{- end -}}
{{- if and $v.otlp.tls.clientAuth (not $s.ca) -}}
{{- include "alloy.fail" "otlp.tls.secret.ca: required when otlp.tls.clientAuth=true." -}}
{{- end -}}
{{- else if not $s.name -}}
{{- include "alloy.fail" "otlp.tls.secret.name: set an existing Secret or secret.create=true when otlp.tls.enabled=true." -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if and $c.otlpTraces $v.traces.sampling.enabled -}}
{{- $p := float64 $v.traces.sampling.percentage -}}
{{- if or (lt $p 0.0) (gt $p 100.0) -}}
{{- include "alloy.fail" "traces.sampling.percentage: must be between 0 and 100." -}}
{{- end -}}
{{- end -}}
{{- if $c.tailSampling -}}
{{- if or $f.multiReplica $f.perNode -}}
{{- include "alloy.fail" "traces.tailSampling: all spans of a trace must reach the same instance. Use a single replica (deployment/statefulset, or a daemonset with controller.singleNode=true) or a load-balancing tier in front (not provided by this chart)." -}}
{{- end -}}
{{- if $v.traces.sampling.enabled -}}
{{- include "alloy.fail" "traces.tailSampling / traces.sampling: enable only one sampling method." -}}
{{- end -}}
{{- end -}}
{{- if and (eq $v.traces.namespace.mode "disabled") (not (empty $v.traces.namespace.aliases)) -}}
{{- include "alloy.fail" "traces.namespace.aliases: cannot copy k8s.namespace.name when traces.namespace.mode=disabled removes it." -}}
{{- end -}}
{{- range $v.traces.namespace.aliases -}}
{{- if eq . "k8s.namespace.name" -}}
{{- include "alloy.fail" "traces.namespace.aliases: k8s.namespace.name is the source attribute and cannot be its own alias." -}}
{{- end -}}
{{- end -}}
{{- if not (has $v.traces.namespace.mode (list "release" "static" "kubernetes" "passthrough" "disabled")) -}}
{{- include "alloy.fail" "traces.namespace.mode: use release, static, kubernetes, passthrough or disabled." -}}
{{- end -}}

{{- /* ---------------- host ---------------- */ -}}
{{- if $c.unixExporter -}}
{{- if ne $type "daemonset" -}}
{{- include "alloy.fail" "host.enabled: host metrics are node-local; set controller.type=daemonset (or scrape existing exporters with metrics.nodeExporter)." -}}
{{- end -}}
{{- if not $v.host.hostAccess.enabled -}}
{{- include "alloy.fail" "host.hostAccess.enabled: without read-only hostPath mounts the exporter would report container metrics as host metrics. Set host.hostAccess.enabled=true to approve, or use metrics.nodeExporter." -}}
{{- end -}}
{{- if and $v.host.network (not $v.host.hostAccess.hostNetwork) -}}
{{- include "alloy.fail" "host.network: host interfaces are only visible with host.hostAccess.hostNetwork=true. Approve hostNetwork or set host.network=false." -}}
{{- end -}}
{{- end -}}

{{- /* ---------------- topology / duplicates ---------------- */ -}}
{{- if and $f.multiReplica (not $v.clustering.enabled) (or $f.scrapes $c.podLogsApi) -}}
{{- include "alloy.fail" "controller.replicas > 1: scraping and Pod log tailing would be duplicated on every replica. Set clustering.enabled=true or use one replica." -}}
{{- end -}}
{{- if and $v.clustering.enabled (eq $type "daemonset") -}}
{{- include "alloy.fail" "clustering.enabled: not supported with daemonset (each node already collects its own data)." -}}
{{- end -}}
{{- if and $f.perNode (or $c.blackbox $c.staticTargets $c.nodeExporter $c.kubeStateMetrics $c.serviceMonitor) -}}
{{- include "alloy.fail" "controller.type=daemonset: blackbox, static targets, node exporter targets, kube-state-metrics and ServiceMonitors would be scraped once per node. Use a deployment/statefulset release for them, or set controller.singleNode=true on a single-node cluster." -}}
{{- end -}}

{{- /* ---------------- persistence ---------------- */ -}}
{{- if $v.persistence.enabled -}}
{{- if and (eq $type "deployment") (gt (int $v.controller.replicas) 1) -}}
{{- include "alloy.fail" "persistence.enabled: a Deployment with several replicas would share one volume (unsafe for WAL/positions). Use controller.type=statefulset." -}}
{{- end -}}
{{- if and (eq $type "daemonset") (not $v.persistence.hostPath) -}}
{{- include "alloy.fail" "persistence.hostPath: daemonset persistence needs an explicit node-local host directory." -}}
{{- end -}}
{{- end -}}

{{- /* ---------------- networking ---------------- */ -}}
{{- if or $v.ingress.enabled $v.route.enabled -}}
{{- if not $f.otlpReceiver -}}
{{- include "alloy.fail" "ingress/route: only the OTLP receiver can be exposed, and no OTLP signal is enabled." -}}
{{- end -}}
{{- range $p := list $v.ingress.port $v.route.port -}}
{{- if not (has $p (list "otlp-http" "otlp-grpc")) -}}
{{- include "alloy.fail" (printf "ingress.port/route.port: %q is not allowed. Only otlp-http or otlp-grpc may be exposed; the management endpoint stays private." $p) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- $ports := dict (toString $v.alloy.listenPort) "alloy.listenPort" -}}
{{- if $f.otlpReceiver -}}
{{- if $v.otlp.grpc.enabled -}}{{- include "alloy.portCheck" (list $ports $v.otlp.grpc.port "otlp.grpc.port") -}}{{- end -}}
{{- if $v.otlp.http.enabled -}}{{- include "alloy.portCheck" (list $ports $v.otlp.http.port "otlp.http.port") -}}{{- end -}}
{{- end -}}
{{- if $c.syslog -}}{{- include "alloy.portCheck" (list $ports $v.logs.syslog.port "logs.syslog.port") -}}{{- end -}}
{{- range $v.extraPorts -}}{{- include "alloy.portCheck" (list $ports .port (printf "extraPorts[%s]" .name)) -}}{{- end -}}

{{- /* ---------------- secrets ---------------- */ -}}
{{- $names := dict -}}
{{- range $name, $_ := $v.extraSecrets -}}
{{- $_ := set $names $name "extraSecrets" -}}
{{- end -}}
{{- range $dest := list "mimir" "loki" "tempo" -}}
{{- if index $f.destinations $dest -}}
{{- $m := include "alloy.destinationTls" (dict "root" $ "dest" $dest) | fromYaml -}}
{{- range $sn := list $m.createdTlsSecret $m.createdAuthSecret -}}
{{- if and $sn (hasKey $names $sn) -}}
{{- include "alloy.fail" (printf "extraSecrets.%s: collides with a Secret generated for %s." $sn $dest) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "alloy.portCheck" -}}
{{- $seen := index . 0 -}}{{- $port := toString (index . 1) -}}{{- $path := index . 2 -}}
{{- if hasKey $seen $port -}}
{{- include "alloy.fail" (printf "%s: port %s is already used by %s." $path $port (index $seen $port)) -}}
{{- end -}}
{{- $_ := set $seen $port $path -}}
{{- end -}}

{{- define "alloy.validateDestination" -}}
{{- $root := .root -}}{{- $dest := .dest -}}
{{- $d := index $root.Values $dest -}}
{{- $a := $d.auth -}}
{{- if not (has $a.type (list "none" "basic" "bearer")) -}}
{{- include "alloy.fail" (printf "%s.auth.type: %q is not supported. Use none, basic or bearer." $dest $a.type) -}}
{{- end -}}
{{- if and (eq $a.type "basic") (not $a.existingSecret) (or (not $a.username) (not $a.password)) -}}
{{- include "alloy.fail" (printf "%s.auth: basic auth needs existingSecret, or both username and password." $dest) -}}
{{- end -}}
{{- if and (eq $a.type "bearer") (not $a.existingSecret) (not $a.token) -}}
{{- include "alloy.fail" (printf "%s.auth: bearer auth needs existingSecret or token." $dest) -}}
{{- end -}}
{{- range $d.secretHeaders -}}
{{- if or (not .name) (not .secretName) (not .key) -}}
{{- include "alloy.fail" (printf "%s.secretHeaders: every entry needs name, secretName and key." $dest) -}}
{{- end -}}
{{- end -}}
{{- $s := $d.tls.secret -}}
{{- if $d.tls.enabled -}}
{{- if $s.create -}}
{{- if and $s.cert (not $s.key) -}}
{{- include "alloy.fail" (printf "%s.tls.secret.key: a client certificate needs its private key." $dest) -}}
{{- end -}}
{{- if and $s.key (not $s.cert) -}}
{{- include "alloy.fail" (printf "%s.tls.secret.cert: a private key needs its client certificate." $dest) -}}
{{- end -}}
{{- if and (not $s.ca) (not $s.cert) -}}
{{- include "alloy.fail" (printf "%s.tls.secret: create=true but no ca/cert/key values were given." $dest) -}}
{{- end -}}
{{- else if $s.name -}}
{{- if and $s.keys.cert (not $s.keys.key) -}}
{{- include "alloy.fail" (printf "%s.tls.secret.keys.key: a client certificate needs its private key." $dest) -}}
{{- end -}}
{{- if and $s.keys.key (not $s.keys.cert) -}}
{{- include "alloy.fail" (printf "%s.tls.secret.keys.cert: a private key needs its client certificate." $dest) -}}
{{- end -}}
{{- if and (not $s.keys.ca) (not $s.keys.cert) -}}
{{- include "alloy.fail" (printf "%s.tls.secret.keys: the existing Secret declares no ca/cert/key keys." $dest) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
