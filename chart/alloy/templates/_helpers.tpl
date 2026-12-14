{{/*
=============================================================================
_helpers.tpl - naming, labels, image references and Alloy syntax utilities.
=============================================================================
*/}}

{{- define "alloy.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Fully qualified app name (namespaced objects). */}}
{{- define "alloy.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Name for cluster-scoped objects. Includes the release namespace so that two
releases with the same name in different namespaces never collide.
*/}}
{{- define "alloy.clusterResourceName" -}}
{{- printf "%s-%s" (include "alloy.fullname" .) .Release.Namespace | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "alloy.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "alloy.selectorLabels" -}}
app.kubernetes.io/name: {{ include "alloy.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "alloy.labels" -}}
helm.sh/chart: {{ include "alloy.chart" . }}
{{ include "alloy.selectorLabels" . }}
app.kubernetes.io/version: {{ include "alloy.imageTag" . | trunc 63 | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/component: telemetry-agent
{{- with .Values.global.labels }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "alloy.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{- default (include "alloy.fullname" .) .Values.serviceAccount.name -}}
{{- else -}}
{{- default (include "alloy.fullname" .) .Values.serviceAccount.name -}}
{{- end -}}
{{- end -}}

{{/* Image tag: explicit tag or the chart appVersion. */}}
{{- define "alloy.imageTag" -}}
{{- default .Chart.AppVersion .Values.image.tag -}}
{{- end -}}

{{/*
Full image reference: [registry/]repository[:tag][@digest].
image.registry wins over global.imageRegistry; both may contain path segments.
*/}}
{{- define "alloy.image" -}}
{{- $registry := .Values.image.registry | default .Values.global.imageRegistry | trimSuffix "/" -}}
{{- $ref := .Values.image.repository -}}
{{- if $registry -}}{{- $ref = printf "%s/%s" $registry $ref -}}{{- end -}}
{{- $tag := include "alloy.imageTag" . -}}
{{- if $tag -}}{{- $ref = printf "%s:%s" $ref $tag -}}{{- end -}}
{{- if .Values.image.digest -}}{{- $ref = printf "%s@%s" $ref .Values.image.digest -}}{{- end -}}
{{- $ref -}}
{{- end -}}

{{/*
Quote a Helm value as an Alloy string literal. JSON string escaping is valid
Alloy string syntax, so toJson is used instead of hand-written escaping.
*/}}
{{- define "alloy.str" -}}
{{- toJson (toString .) -}}
{{- end -}}

{{/* Render a list of strings as an Alloy list literal: ["a", "b"]. */}}
{{- define "alloy.strList" -}}
{{- $out := list -}}
{{- range . }}{{- $out = append $out (toJson (toString .)) -}}{{- end -}}
[{{ join ", " $out }}]
{{- end -}}

{{/* Render a map of strings as an Alloy object literal: {"k" = "v"}. */}}
{{- define "alloy.strMap" -}}
{{- $out := list -}}
{{- range $k, $v := . }}{{- $out = append $out (printf "%s = %s" (toJson (toString $k)) (toJson (toString $v))) -}}{{- end -}}
{{ printf "{%s}" (join ", " $out) }}
{{- end -}}

{{/* Kubernetes Service name of the bundled kube-state-metrics dependency.
Naming contract (verify against the approved chart):
  name     = kubeStateMetrics.fullnameOverride, else
             <release>-<nameOverride> (or <release> if it already contains nameOverride)
  port     = 8080 ("http")
  namespace = release namespace
*/}}
{{- define "alloy.ksmServiceName" -}}
{{- $ksm := .Values.kubeStateMetrics -}}
{{- if $ksm.fullnameOverride -}}
{{- $ksm.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default "kube-state-metrics" $ksm.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{- define "alloy.ksmAddress" -}}
{{- printf "%s.%s.svc:%d" (include "alloy.ksmServiceName" .) .Release.Namespace (int (dig "service" "port" 8080 .Values.kubeStateMetrics)) -}}
{{- end -}}
