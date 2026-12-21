{{/*
=============================================================================
_rbac.tpl - feature-driven least-privilege RBAC.

1. "alloy.rbacCatalog" is the capability -> permission table. It is the ONLY
   place that knows which Kubernetes API calls a chart feature makes. To add a
   feature, add one entry here (see docs/adding-capabilities.md).
2. "alloy.rbacRules" collects the entries of enabled capabilities (from
   alloy.features), merges identical apiGroup/resource pairs, deduplicates and
   sorts verbs, and splits namespaced from cluster-scoped rules.
No wildcards, no Secret/ConfigMap access, nothing for disabled features.
=============================================================================
*/}}
{{- define "alloy.rbacCatalog" -}}
# capability: list of [apiGroup, resource, verbs, clusterScoped]
podDiscovery:
  - ["", "pods", ["get", "list", "watch"], false]
podLogsApi:
  - ["", "pods/log", ["get"], false]
events:
  - ["", "events", ["get", "list", "watch"], false]
serviceDiscovery:
  - ["", "services", ["list", "watch"], false]
  - ["", "pods", ["list", "watch"], false]
  - ["discovery.k8s.io", "endpointslices", ["list", "watch"], false]
serviceMonitor:
  - ["monitoring.coreos.com", "servicemonitors", ["get", "list", "watch"], false]
  - ["", "services", ["list", "watch"], false]
  - ["", "endpoints", ["list", "watch"], false]
  - ["", "pods", ["list", "watch"], false]
  - ["discovery.k8s.io", "endpointslices", ["list", "watch"], false]
podMonitor:
  - ["monitoring.coreos.com", "podmonitors", ["get", "list", "watch"], false]
  - ["", "pods", ["list", "watch"], false]
# Alloy v1.22 derives k8s.deployment.name from the ReplicaSet name and no
# longer watches ReplicaSets (otelcol.processor.k8sattributes reference), so
# only Pods are needed.
k8sAttributes:
  - ["", "pods", ["get", "list", "watch"], false]
nodes:
  - ["", "nodes", ["get", "list", "watch"], true]
nodesMetrics:
  - ["", "nodes/metrics", ["get"], true]
nodesProxy:
  - ["", "nodes/proxy", ["get"], true]
{{- end -}}

{{- define "alloy.rbacRules" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- $c := $f.capabilities -}}
{{- $cat := include "alloy.rbacCatalog" . | fromYaml -}}
{{- $active := list -}}
{{- if $f.podSource }}{{ $active = append $active "podDiscovery" }}{{ end -}}
{{- if $c.podLogsApi }}{{ $active = append $active "podLogsApi" }}{{ end -}}
{{- if $c.events }}{{ $active = append $active "events" }}{{ end -}}
{{- if $c.serviceDiscovery }}{{ $active = append $active "serviceDiscovery" }}{{ end -}}
{{- if $c.serviceMonitor }}{{ $active = append $active "serviceMonitor" }}{{ end -}}
{{- if $c.podMonitor }}{{ $active = append $active "podMonitor" }}{{ end -}}
{{- if $c.k8sAttributes }}{{ $active = append $active "k8sAttributes" }}{{ end -}}
{{- if or $c.kubelet $c.cadvisor -}}
{{- $active = append $active "nodes" -}}
{{- if eq .Values.metrics.kubelet.accessMode "apiserverProxy" -}}
{{- $active = append $active "nodesProxy" -}}
{{- else -}}
{{- $active = append $active "nodesMetrics" -}}
{{- end -}}
{{- end -}}
{{- $ns := dict -}}{{- $cl := dict -}}
{{- range $cap := $active -}}
{{- range $entry := index $cat $cap -}}
{{- $group := index $entry 0 -}}{{- $res := index $entry 1 -}}
{{- $target := ternary $cl $ns (index $entry 3) -}}
{{- $key := printf "%s|%s" $group $res -}}
{{- $verbs := concat (get $target $key | default list) (index $entry 2) | uniq | sortAlpha -}}
{{- $_ := set $target $key $verbs -}}
{{- end -}}
{{- end -}}
namespaced:
{{- range $key := keys $ns | sortAlpha }}
{{- $p := splitList "|" $key }}
  - apiGroups: [{{ index $p 0 | quote }}]
    resources: [{{ index $p 1 | quote }}]
    verbs: {{ toJson (index $ns $key) }}
{{- end }}
{{- with .Values.rbac.extraRules }}
{{ toYaml . | indent 2 }}
{{- end }}
cluster:
{{- range $key := keys $cl | sortAlpha }}
{{- $p := splitList "|" $key }}
  - apiGroups: [{{ index $p 0 | quote }}]
    resources: [{{ index $p 1 | quote }}]
    verbs: {{ toJson (index $cl $key) }}
{{- end }}
{{- with .Values.rbac.extraClusterRules }}
{{ toYaml . | indent 2 }}
{{- end }}
{{- end -}}

{{/* Namespaces that receive Roles/RoleBindings. */}}
{{- define "alloy.rbacNamespaces" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- toJson ($f.namespaces | default list) -}}
{{- end -}}
