{{/*
=============================================================================
_features.tpl - the single feature-resolution helper.

Reads values.yaml once and returns a flat YAML document describing what is
actually enabled. Every other template (Alloy config, RBAC, volumes, ports,
token mounting, validation) reads THIS result instead of re-deriving it, so the
generated configuration and the generated permissions cannot drift apart.

Usage:  {{- $f := include "alloy.features" . | fromYaml -}}
=============================================================================
*/}}
{{- define "alloy.features" -}}
{{- $v := .Values -}}
{{- $m := $v.metrics -}}
{{- $l := $v.logs -}}
{{- $t := $v.traces -}}
{{- $metrics := $m.enabled | default false -}}
{{- $logs := $l.enabled | default false -}}
{{- $traces := $t.enabled | default false -}}
{{- $host := $v.host.enabled | default false -}}
{{- $type := $v.controller.type -}}
{{- $multi := and (ne $type "daemonset") (gt (int $v.controller.replicas) 1) -}}
{{- /* singleNode: explicit opt-in that a DaemonSet runs on exactly one node. */ -}}
{{- $singleNode := and (eq $type "daemonset") ($v.controller.singleNode | default false) -}}
{{- /* perNode: one instance per node, so cluster-wide targets would be duplicated. */ -}}
{{- $perNode := and (eq $type "daemonset") (not $singleNode) -}}

{{- /* ---- capabilities ---- */ -}}
{{- $c := dict -}}
{{- $_ := set $c "selfMonitoring" (and $metrics $m.selfMonitoring.enabled) -}}
{{- $_ := set $c "annotationDiscovery" (and $metrics $m.annotationDiscovery.enabled) -}}
{{- $_ := set $c "serviceDiscovery" (and $metrics $m.serviceDiscovery.enabled) -}}
{{- $_ := set $c "podDiscovery" (and $metrics $m.podDiscovery.enabled) -}}
{{- $_ := set $c "serviceMonitor" (and $metrics $m.serviceMonitor.enabled) -}}
{{- $_ := set $c "podMonitor" (and $metrics $m.podMonitor.enabled) -}}
{{- $_ := set $c "kubelet" (and $metrics $m.kubelet.enabled) -}}
{{- $_ := set $c "cadvisor" (and $metrics $m.cadvisor.enabled) -}}
{{- $_ := set $c "kubeStateMetrics" (and $metrics $v.kubeStateMetrics.enabled) -}}
{{- $_ := set $c "nodeExporter" (and $metrics $m.nodeExporter.enabled) -}}
{{- $_ := set $c "staticTargets" (and $metrics $m.staticTargets.enabled) -}}
{{- $_ := set $c "blackbox" (and $metrics $m.blackbox.enabled) -}}
{{- $_ := set $c "otlpMetrics" (and $metrics $m.otlp.enabled) -}}
{{- $_ := set $c "podLogsApi" (and $logs $l.pods.enabled (eq $l.pods.mode "kubernetesApi")) -}}
{{- $_ := set $c "podLogsFiles" (and $logs $l.pods.enabled (eq $l.pods.mode "files")) -}}
{{- $_ := set $c "events" (and $logs $l.events.enabled) -}}
{{- $_ := set $c "journal" (and $logs $l.journal.enabled) -}}
{{- $_ := set $c "fileLogs" (and $logs $l.files.enabled) -}}
{{- $_ := set $c "syslog" (and $logs $l.syslog.enabled) -}}
{{- $_ := set $c "otlpLogs" (and $logs $l.otlp.enabled) -}}
{{- $_ := set $c "otlpTraces" $traces -}}
{{- $_ := set $c "k8sAttributes" (and (or $traces $c.otlpMetrics $c.otlpLogs) $t.kubernetesAttributes.enabled) -}}
{{- $_ := set $c "tailSampling" (and $traces $t.tailSampling.enabled) -}}
{{- $_ := set $c "unixExporter" $host -}}

{{- /* Shared Pod discovery component (logs API tailing, annotation/pod discovery, file logs). */ -}}
{{- $podSource := or $c.annotationDiscovery $c.podDiscovery $c.podLogsApi $c.podLogsFiles -}}
{{- $otlpReceiver := or $c.otlpTraces $c.otlpMetrics $c.otlpLogs -}}
{{- $scrapes := or $c.selfMonitoring $c.annotationDiscovery $c.serviceDiscovery $c.podDiscovery $c.kubelet $c.cadvisor $c.kubeStateMetrics $c.nodeExporter $c.staticTargets $c.blackbox $c.unixExporter -}}

{{- /* ---- namespaces watched by discovery (single source for RBAC too) ---- */ -}}
{{- $scope := $v.rbac.scope -}}
{{- $namespaces := list -}}
{{- if eq $scope "namespace" -}}
{{- $namespaces = list .Release.Namespace -}}
{{- else if eq $scope "selectedNamespaces" -}}
{{- $namespaces = $v.rbac.namespaces | default list | uniq -}}
{{- end -}}

{{- /* ---- Kubernetes API usage ---- */ -}}
{{- $namespacedApi := or $podSource $c.serviceDiscovery $c.serviceMonitor $c.podMonitor $c.events $c.k8sAttributes -}}
{{- $clusterApi := or $c.kubelet $c.cadvisor -}}
{{- $extraApi := or (not (empty $v.rbac.extraRules)) (not (empty $v.rbac.extraClusterRules)) -}}

signals:
  metrics: {{ $metrics }}
  logs: {{ $logs }}
  traces: {{ $traces }}
  host: {{ $host }}
capabilities:
{{ toYaml $c | indent 2 }}
destinations:
  mimir: {{ or $metrics $host }}
  loki: {{ $logs }}
  tempo: {{ $traces }}
podSource: {{ $podSource }}
otlpReceiver: {{ $otlpReceiver }}
scrapes: {{ $scrapes }}
clustering: {{ $v.clustering.enabled }}
multiReplica: {{ $multi }}
nodeLocal: {{ eq $type "daemonset" }}
singleNode: {{ $singleNode }}
perNode: {{ $perNode }}
scope: {{ $scope }}
namespaces: {{ toJson $namespaces }}
needsNamespacedApi: {{ $namespacedApi }}
needsClusterApi: {{ $clusterApi }}
needsKubeApi: {{ or $namespacedApi $clusterApi $extraApi }}
needsLogHostPath: {{ or $c.podLogsFiles $c.journal $c.fileLogs }}
needsHostRoot: {{ $c.unixExporter }}
needsGlobalCaMount: {{ and $c.blackbox (or $v.global.tls.caSecret.name $v.global.tls.caConfigMap.name | empty | not) }}
{{- end -}}

{{/*
Watched-namespace block for Alloy Kubernetes components.
Empty list (cluster scope) -> no block, i.e. all namespaces.
*/}}
{{- define "alloy.namespacesBlock" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- if $f.namespaces }}
namespaces {
  names = {{ include "alloy.strList" $f.namespaces }}
}
{{- end }}
{{- end -}}

{{/* Alloy list literal of watched namespaces for components taking a plain attribute. */}}
{{- define "alloy.namespacesAttr" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- include "alloy.strList" ($f.namespaces | default list) -}}
{{- end -}}

{{/* clustering { enabled = true } block for components that support it. */}}
{{- define "alloy.componentClustering" -}}
{{- if .Values.clustering.enabled }}
clustering {
  enabled = true
}
{{- end }}
{{- end -}}
