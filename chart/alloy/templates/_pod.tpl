{{/*
=============================================================================
_pod.tpl - the shared PodSpec used by Deployment, DaemonSet and StatefulSet.
Volumes, mounts, ports and environment variables are derived from
alloy.features and alloy.destinationTls only.
=============================================================================
*/}}

{{/* Container ports derived from enabled features. */}}
{{- define "alloy.ports" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
- name: http-metrics
  containerPort: {{ .Values.alloy.listenPort }}
  protocol: TCP
{{- if $f.otlpReceiver }}
{{- if .Values.otlp.grpc.enabled }}
- name: otlp-grpc
  containerPort: {{ .Values.otlp.grpc.port }}
  protocol: TCP
{{- end }}
{{- if .Values.otlp.http.enabled }}
- name: otlp-http
  containerPort: {{ .Values.otlp.http.port }}
  protocol: TCP
{{- end }}
{{- end }}
{{- if $f.capabilities.syslog }}
- name: syslog
  containerPort: {{ .Values.logs.syslog.port }}
  protocol: {{ upper .Values.logs.syslog.protocol }}
{{- end }}
{{- range .Values.extraPorts }}
- name: {{ .name }}
  containerPort: {{ .port }}
  protocol: {{ .protocol | default "TCP" }}
{{- end }}
{{- end -}}

{{/* Destination models of all required destinations, as a YAML list. */}}
{{- define "alloy.destinationModels" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- range $dest := list "mimir" "loki" "tempo" }}
{{- if index $f.destinations $dest }}
- {{ include "alloy.destinationTls" (dict "root" $ "dest" $dest) | fromYaml | toJson }}
{{- end }}
{{- end }}
{{- end -}}

{{- define "alloy.env" -}}
- name: POD_NAME
  valueFrom: {fieldRef: {fieldPath: metadata.name}}
- name: POD_NAMESPACE
  valueFrom: {fieldRef: {fieldPath: metadata.namespace}}
- name: POD_IP
  valueFrom: {fieldRef: {fieldPath: status.podIP}}
- name: NODE_NAME
  valueFrom: {fieldRef: {fieldPath: spec.nodeName}}
{{- with .Values.global.proxy }}
{{- if .httpProxy }}
- name: HTTP_PROXY
  value: {{ .httpProxy | quote }}
{{- end }}
{{- if .httpsProxy }}
- name: HTTPS_PROXY
  value: {{ .httpsProxy | quote }}
{{- end }}
{{- if .noProxy }}
- name: NO_PROXY
  value: {{ .noProxy | quote }}
{{- end }}
{{- end }}
{{- range $m := include "alloy.destinationModels" . | fromYamlArray }}
{{- range $m.env }}
- name: {{ .name }}
  valueFrom:
    secretKeyRef:
      name: {{ .secretName }}
      key: {{ .key }}
{{- end }}
{{- end }}
{{- with .Values.env }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "alloy.volumeMounts" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
- name: config
  mountPath: /etc/alloy
  readOnly: true
- name: storage
  mountPath: {{ .Values.persistence.mountPath }}
- name: tmp
  mountPath: /tmp
{{- range $m := include "alloy.destinationModels" . | fromYamlArray }}
{{- if $m.needsVolume }}
- name: {{ $m.volumeName }}
  mountPath: {{ $m.mountPath }}
  readOnly: true
{{- end }}
{{- end }}
{{- if $f.otlpReceiver }}
{{- $o := include "alloy.otlpServerTls" . | fromYaml }}
{{- if $o.enabled }}
- name: certs-otlp
  mountPath: {{ $o.mountPath }}
  readOnly: true
{{- end }}
{{- end }}
{{- if $f.needsGlobalCaMount }}
- name: certs-global
  mountPath: /etc/alloy/certs/global
  readOnly: true
{{- end }}
{{- if $f.needsLogHostPath }}
- name: host-logs
  mountPath: {{ .Values.logs.hostAccess.rootPath }}
  readOnly: true
{{- end }}
{{- if $f.needsHostRoot }}
- name: host-proc
  mountPath: /host/proc
  readOnly: true
- name: host-sys
  mountPath: /host/sys
  readOnly: true
- name: host-root
  mountPath: /host/root
  readOnly: true
  mountPropagation: HostToContainer
{{- end }}
{{- range .Values.extraSecretMounts }}
- name: {{ .name }}
  mountPath: {{ .mountPath }}
  readOnly: true
{{- end }}
{{- with .Values.extraVolumeMounts }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "alloy.volumes" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- $type := .Values.controller.type -}}
- name: config
  configMap:
    name: {{ include "alloy.fullname" . }}
{{- if not (and .Values.persistence.enabled (eq $type "statefulset")) }}
- name: storage
{{- if and .Values.persistence.enabled (eq $type "deployment") }}
  persistentVolumeClaim:
    claimName: {{ .Values.persistence.existingClaim | default (include "alloy.fullname" .) }}
{{- else if and .Values.persistence.enabled (eq $type "daemonset") }}
  hostPath:
    path: {{ .Values.persistence.hostPath }}
    type: DirectoryOrCreate
{{- else }}
  emptyDir: {}
{{- end }}
{{- end }}
- name: tmp
  emptyDir: {}
{{- range $m := include "alloy.destinationModels" . | fromYamlArray }}
{{- if $m.needsVolume }}
- name: {{ $m.volumeName }}
  projected:
    defaultMode: 0440
    sources:
      {{- with $m.ca }}
      {{- if eq .kind "secret" }}
      - secret:
          name: {{ .name }}
          items:
            - {key: {{ .key | quote }}, path: ca.crt}
      {{- else }}
      - configMap:
          name: {{ .name }}
          items:
            - {key: {{ .key | quote }}, path: ca.crt}
      {{- end }}
      {{- end }}
      {{- with $m.clientSecret }}
      - secret:
          name: {{ .name }}
          items:
            - {key: {{ .certKey | quote }}, path: tls.crt}
            - {key: {{ .keyKey | quote }}, path: tls.key}
      {{- end }}
{{- end }}
{{- end }}
{{- if $f.otlpReceiver }}
{{- $o := include "alloy.otlpServerTls" . | fromYaml }}
{{- if $o.enabled }}
- name: certs-otlp
  secret:
    secretName: {{ $o.secretName }}
    defaultMode: 0440
    items:
      {{- range $o.items }}
      - {key: {{ .key | quote }}, path: {{ .path }}}
      {{- end }}
{{- end }}
{{- end }}
{{- if $f.needsGlobalCaMount }}
{{- $g := .Values.global.tls }}
- name: certs-global
  projected:
    defaultMode: 0440
    sources:
      {{- if $g.caSecret.name }}
      - secret:
          name: {{ $g.caSecret.name }}
          items:
            - {key: {{ $g.caSecret.key | default "ca.crt" | quote }}, path: ca.crt}
      {{- else }}
      - configMap:
          name: {{ $g.caConfigMap.name }}
          items:
            - {key: {{ $g.caConfigMap.key | default "ca.crt" | quote }}, path: ca.crt}
      {{- end }}
{{- end }}
{{- if $f.needsLogHostPath }}
- name: host-logs
  hostPath:
    path: {{ .Values.logs.hostAccess.rootPath }}
    type: Directory
{{- end }}
{{- if $f.needsHostRoot }}
- name: host-proc
  hostPath: {path: /proc, type: Directory}
- name: host-sys
  hostPath: {path: /sys, type: Directory}
- name: host-root
  hostPath: {path: /, type: Directory}
{{- end }}
{{- range .Values.extraSecretMounts }}
- name: {{ .name }}
  secret:
    secretName: {{ .secretName }}
    defaultMode: 0440
    {{- with .items }}
    items:
      {{- toYaml . | nindent 6 }}
    {{- end }}
{{- end }}
{{- with .Values.extraVolumes }}
{{ toYaml . }}
{{- end }}
{{- end -}}

{{- define "alloy.args" -}}
- run
- /etc/alloy/config.alloy
- --storage.path={{ .Values.persistence.mountPath }}
- --server.http.listen-addr=0.0.0.0:{{ .Values.alloy.listenPort }}
- --stability.level={{ .Values.alloy.stabilityLevel }}
{{- if .Values.alloy.disableReporting }}
- --disable-reporting
{{- end }}
{{- if .Values.clustering.enabled }}
- --cluster.enabled=true
- --cluster.name={{ include "alloy.fullname" . }}
- --cluster.join-addresses={{ include "alloy.fullname" . }}-cluster.{{ .Release.Namespace }}.svc:{{ .Values.clustering.port }}
- --cluster.advertise-address=$(POD_IP):{{ .Values.clustering.port }}
{{- end }}
{{- range .Values.alloy.extraArgs }}
- {{ . }}
{{- end }}
{{- end -}}

{{- define "alloy.containerSecurityContext" -}}
{{- $sc := deepCopy .Values.securityContext -}}
{{- if and (not .Values.openshift.enabled) (not (hasKey $sc "runAsUser")) -}}
{{- $_ := set $sc "runAsUser" (int .Values.alloy.runAsUser) -}}
{{- $_ := set $sc "runAsGroup" (int .Values.alloy.runAsGroup) -}}
{{- end -}}
{{- toYaml $sc -}}
{{- end -}}

{{- define "alloy.podSpec" -}}
{{- $f := include "alloy.features" . | fromYaml -}}
{{- $automount := .Values.serviceAccount.automountToken -}}
{{- if eq (toString $automount) "auto" }}{{ $automount = $f.needsKubeApi }}{{ end -}}
{{- $hostNet := and $f.needsHostRoot .Values.host.hostAccess.hostNetwork -}}
serviceAccountName: {{ include "alloy.serviceAccountName" . }}
automountServiceAccountToken: {{ $automount }}
{{- with .Values.global.imagePullSecrets }}
imagePullSecrets:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- $psc := deepCopy .Values.podSecurityContext }}
{{- if and (not .Values.openshift.enabled) (not (hasKey $psc "fsGroup")) }}
{{- $_ := set $psc "fsGroup" (int .Values.alloy.runAsGroup) }}
{{- end }}
securityContext:
  {{- toYaml $psc | nindent 2 }}
{{- if $hostNet }}
hostNetwork: true
dnsPolicy: ClusterFirstWithHostNet
{{- else if .Values.controller.dnsPolicy }}
dnsPolicy: {{ .Values.controller.dnsPolicy }}
{{- end }}
{{- with .Values.controller.dnsConfig }}
dnsConfig:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.controller.hostAliases }}
hostAliases:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.controller.priorityClassName }}
priorityClassName: {{ . }}
{{- end }}
terminationGracePeriodSeconds: {{ .Values.controller.terminationGracePeriodSeconds }}
{{- with .Values.controller.nodeSelector }}
nodeSelector:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.controller.tolerations }}
tolerations:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.controller.affinity }}
affinity:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- with .Values.controller.topologySpreadConstraints }}
topologySpreadConstraints:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- if or .Values.configValidation.enabled .Values.initContainers }}
initContainers:
  {{- if .Values.configValidation.enabled }}
  - name: config-validation
    image: {{ include "alloy.image" . }}
    imagePullPolicy: {{ .Values.image.pullPolicy }}
    args:
      - validate
      - /etc/alloy/config.alloy
      - --stability.level={{ .Values.alloy.stabilityLevel }}
    env:
      {{- include "alloy.env" . | nindent 6 }}
    {{- with .Values.envFrom }}
    envFrom:
      {{- toYaml . | nindent 6 }}
    {{- end }}
    securityContext:
      {{- include "alloy.containerSecurityContext" . | nindent 6 }}
    resources:
      requests: {cpu: 10m, memory: 64Mi}
      limits: {memory: 256Mi}
    volumeMounts:
      {{- include "alloy.volumeMounts" . | nindent 6 }}
  {{- end }}
  {{- with .Values.initContainers }}
  {{- toYaml . | nindent 2 }}
  {{- end }}
{{- end }}
containers:
  - name: alloy
    image: {{ include "alloy.image" . }}
    imagePullPolicy: {{ .Values.image.pullPolicy }}
    args:
      {{- include "alloy.args" . | nindent 6 }}
    env:
      {{- include "alloy.env" . | nindent 6 }}
    {{- with .Values.envFrom }}
    envFrom:
      {{- toYaml . | nindent 6 }}
    {{- end }}
    ports:
      {{- include "alloy.ports" . | nindent 6 }}
    {{- with .Values.probes.readiness }}
    {{- if .enabled }}
    readinessProbe:
      httpGet: {path: /-/ready, port: http-metrics}
      initialDelaySeconds: {{ .initialDelaySeconds }}
      periodSeconds: {{ .periodSeconds }}
      timeoutSeconds: {{ .timeoutSeconds }}
      failureThreshold: {{ .failureThreshold }}
    {{- end }}
    {{- end }}
    {{- with .Values.probes.liveness }}
    {{- if .enabled }}
    livenessProbe:
      httpGet: {path: /-/healthy, port: http-metrics}
      initialDelaySeconds: {{ .initialDelaySeconds }}
      periodSeconds: {{ .periodSeconds }}
      timeoutSeconds: {{ .timeoutSeconds }}
      failureThreshold: {{ .failureThreshold }}
    {{- end }}
    {{- end }}
    {{- with .Values.probes.startup }}
    {{- if .enabled }}
    startupProbe:
      httpGet: {path: /-/ready, port: http-metrics}
      periodSeconds: {{ .periodSeconds }}
      failureThreshold: {{ .failureThreshold }}
    {{- end }}
    {{- end }}
    {{- with .Values.lifecycle }}
    lifecycle:
      {{- toYaml . | nindent 6 }}
    {{- end }}
    resources:
      {{- toYaml .Values.resources | nindent 6 }}
    securityContext:
      {{- include "alloy.containerSecurityContext" . | nindent 6 }}
    volumeMounts:
      {{- include "alloy.volumeMounts" . | nindent 6 }}
  {{- with .Values.extraContainers }}
  {{- toYaml . | nindent 2 }}
  {{- end }}
volumes:
  {{- include "alloy.volumes" . | nindent 2 }}
{{- end -}}

{{/* Pod template metadata (labels + checksum annotations). */}}
{{- define "alloy.podMetadata" -}}
labels:
  {{- include "alloy.selectorLabels" . | nindent 2 }}
  {{- with .Values.controller.podLabels }}
  {{- toYaml . | nindent 2 }}
  {{- end }}
annotations:
  kubectl.kubernetes.io/default-container: alloy
  {{- if eq .Values.configReload.strategy "checksum" }}
  checksum/config: {{ include (print $.Template.BasePath "/configmap.yaml") . | sha256sum }}
  checksum/secrets: {{ include (print $.Template.BasePath "/secrets.yaml") . | sha256sum }}
  {{- end }}
  {{- with .Values.controller.podAnnotations }}
  {{- toYaml . | nindent 2 }}
  {{- end }}
{{- end -}}
