{{/*
=============================================================================
_alloy.tpl - small helpers used by the config fragments.
=============================================================================
*/}}

{{/* Tenant for a destination: destination tenantId, else global.tenantId. */}}
{{- define "alloy.tenant" -}}
{{- $d := index .root.Values .dest -}}
{{- $d.tenantId | default .root.Values.global.tenantId | default "" -}}
{{- end -}}

{{/*
Alloy object literal with all request headers of a destination:
X-Scope-OrgID (when a tenant is set and withTenant=true), static headers and
Secret-backed headers (sys.env references). Empty string when none.
*/}}
{{- define "alloy.headers" -}}
{{- $root := .root -}}{{- $dest := .dest -}}
{{- $d := index $root.Values $dest -}}
{{- $m := include "alloy.destinationTls" (dict "root" $root "dest" $dest) | fromYaml -}}
{{- $out := list -}}
{{- $tenant := include "alloy.tenant" . -}}
{{- if and $tenant .withTenant -}}
{{- $out = append $out (printf "%s = %s" (toJson "X-Scope-OrgID") (toJson $tenant)) -}}
{{- end -}}
{{- range $k := keys ($d.headers | default dict) | sortAlpha -}}
{{- $out = append $out (printf "%s = %s" (toJson $k) (toJson (toString (index $d.headers $k)))) -}}
{{- end -}}
{{- range $m.env -}}
{{- if .header -}}
{{- $out = append $out (printf "%s = sys.env(%s)" (toJson .header) (toJson .name)) -}}
{{- end -}}
{{- end -}}
{{- if $out -}}{{ printf "{\n  %s,\n}" (join ",\n  " $out) }}{{- end -}}
{{- end -}}

{{/* External labels for Prometheus / Loki (cluster, environment, extraLabels). */}}
{{- define "alloy.externalLabels" -}}
{{- $v := .Values -}}
{{- $l := dict -}}
{{- if and $v.enrichment.cluster $v.global.clusterName }}{{ $_ := set $l "cluster" $v.global.clusterName }}{{ end -}}
{{- if and $v.enrichment.environment $v.global.environment }}{{ $_ := set $l "environment" $v.global.environment }}{{ end -}}
{{- range $k, $val := $v.enrichment.extraLabels }}{{ $_ := set $l $k $val }}{{ end -}}
{{- if $l }}external_labels = {{ include "alloy.strMap" $l }}{{ end -}}
{{- end -}}

{{/*
Standard Kubernetes metadata relabel rules (namespace, pod, container, node),
controlled by enrichment.*. Input: dict root, container (bool).
*/}}
{{- define "alloy.k8sLabelRules" -}}
{{- $e := .root.Values.enrichment -}}
{{- if $e.namespace }}
rule {
  source_labels = ["__meta_kubernetes_namespace"]
  target_label  = "namespace"
}
{{- end }}
{{- if $e.pod }}
rule {
  source_labels = ["__meta_kubernetes_pod_name"]
  target_label  = "pod"
}
{{- end }}
{{- if and $e.container .container }}
rule {
  source_labels = ["__meta_kubernetes_pod_container_name"]
  target_label  = "container"
}
{{- end }}
{{- if $e.node }}
rule {
  source_labels = ["__meta_kubernetes_pod_node_name"]
  target_label  = "node"
}
{{- end }}
{{- end -}}

{{/* Node-local selector for DaemonSets (watch only this node's objects). */}}
{{- define "alloy.nodeSelectorBlock" -}}
{{- if eq .root.Values.controller.type "daemonset" }}
selectors {
  role  = {{ toJson .role }}
  field = "{{ .field }}=" + sys.env("NODE_NAME")
}
{{- end }}
{{- end -}}

{{/* Common scrape attributes. */}}
{{- define "alloy.scrapeDefaults" -}}
scrape_interval = {{ toJson .Values.metrics.scrapeInterval }}
scrape_timeout  = {{ toJson .Values.metrics.scrapeTimeout }}
forward_to      = [prometheus.relabel.metrics_common.receiver]
{{- end -}}

{{/* Relabel rules shared by API and file based Pod log collection. */}}
{{- define "alloy.podLogRules" -}}
{{- $l := .Values.logs -}}
{{- if $l.excludeContainers }}
rule {
  source_labels = ["__meta_kubernetes_pod_container_name"]
  regex         = {{ toJson (join "|" $l.excludeContainers) }}
  action        = "drop"
}
{{- end }}
{{- if $l.excludePods }}
rule {
  source_labels = ["__meta_kubernetes_pod_name"]
  regex         = {{ toJson (join "|" $l.excludePods) }}
  action        = "drop"
}
{{- end }}
{{- include "alloy.k8sLabelRules" (dict "root" . "container" true) }}
{{- include "alloy.appLabelRules" . }}
{{- include "alloy.serviceNameRules" . }}
rule {
  source_labels = ["__meta_kubernetes_namespace", "__meta_kubernetes_pod_container_name"]
  separator     = "/"
  target_label  = "job"
}
{{- end -}}

{{/*
output { <signal> = [<next stage>.input] } for an OTLP pipeline stage.
Input: dict id (component id) chains (signal -> ordered list of component ids).
*/}}
{{- define "alloy.otlpOutput" -}}
{{- $id := .id -}}
output {
{{- range $sig := list "metrics" "logs" "traces" }}
{{- $chain := index $.chains $sig | default list }}
{{- range $i, $stage := $chain }}
{{- if and (eq $stage $id) (lt (add1 $i) (len $chain)) }}
  {{ $sig }} = [{{ index $chain (add1 $i) }}.input]
{{- end }}
{{- end }}
{{- end }}
}
{{- end -}}

{{/*
"app" label from standard application labels (bounded: one value per workload).
Precedence (highest first): app.kubernetes.io/name, app, k8s-app.
Rules run lowest precedence first so the highest non-empty value wins.
Controlled by enrichment.app.
*/}}
{{- define "alloy.appLabelRules" -}}
{{- if .Values.enrichment.app }}
{{- range $src := list "__meta_kubernetes_pod_label_k8s_app" "__meta_kubernetes_pod_label_app" "__meta_kubernetes_pod_label_app_kubernetes_io_name" }}
rule {
  source_labels = [{{ toJson $src }}]
  regex         = "(.+)"
  target_label  = "app"
}
{{- end }}
{{- end }}
{{- end -}}

{{/*
"service_name" label for Loki (Loki 3 uses it as the service identity).
Precedence (highest first): annotation resource.opentelemetry.io/service.name,
label app.kubernetes.io/name, label app, label k8s-app, container name.
Controlled by enrichment.serviceName.
*/}}
{{- define "alloy.serviceNameRules" -}}
{{- if .Values.enrichment.serviceName }}
{{- range $src := list "__meta_kubernetes_pod_container_name" "__meta_kubernetes_pod_label_k8s_app" "__meta_kubernetes_pod_label_app" "__meta_kubernetes_pod_label_app_kubernetes_io_name" "__meta_kubernetes_pod_annotation_resource_opentelemetry_io_service_name" }}
rule {
  source_labels = [{{ toJson $src }}]
  regex         = "(.+)"
  target_label  = "service_name"
}
{{- end }}
{{- end }}
{{- end -}}

{{/*
Drop rules for the bundled kube-state-metrics dependency so that annotation
based discovery never scrapes it a second time (it is scraped by the
kube_state_metrics component). Input: dict root, role ("pod" | "service").
*/}}
{{- define "alloy.ksmDropRules" -}}
{{- $root := .root -}}
{{- if and $root.Values.metrics.enabled $root.Values.kubeStateMetrics.enabled }}
{{- if eq .role "service" }}
// Bundled kube-state-metrics is scraped by its own component.
rule {
  source_labels = ["__meta_kubernetes_namespace", "__meta_kubernetes_service_name"]
  regex         = {{ toJson (printf "%s;%s" $root.Release.Namespace (include "alloy.ksmServiceName" $root)) }}
  action        = "drop"
}
{{- else }}
// Bundled kube-state-metrics is scraped by its own component.
rule {
  source_labels = ["__meta_kubernetes_namespace", "__meta_kubernetes_pod_label_app_kubernetes_io_name", "__meta_kubernetes_pod_label_app_kubernetes_io_instance"]
  regex         = {{ toJson (printf "%s;%s;%s" $root.Release.Namespace ($root.Values.kubeStateMetrics.nameOverride | default "kube-state-metrics") $root.Release.Name) }}
  action        = "drop"
}
{{- end }}
{{- end }}
{{- end -}}
