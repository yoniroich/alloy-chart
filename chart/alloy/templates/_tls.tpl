{{/*
=============================================================================
_tls.tpl - one normalized model per destination for TLS and credentials.

"alloy.destinationTls" resolves where the CA, client certificate/key and auth
credentials come from. The SAME model is used to render:
  * the projected volume + read-only mount   (_pod.tpl)
  * the secretKeyRef environment variables    (_pod.tpl)
  * the chart-managed Secrets                 (secrets.yaml)
  * the Alloy tls / auth blocks               (config fragments)
so file paths, volume names and Alloy references always match.

CA precedence (docs/DECISIONS.md):
  destination caSecret -> destination caConfigMap -> CA inside the destination
  tls.secret -> global.tls.caSecret -> global.tls.caConfigMap -> system trust.
Client certificates are per destination and never inherited.
=============================================================================
*/}}
{{- define "alloy.destinationTls" -}}
{{- $root := .root -}}{{- $dest := .dest -}}
{{- $d := index $root.Values $dest -}}
{{- $g := $root.Values.global.tls -}}
{{- $t := $d.tls -}}
{{- $s := $t.secret -}}
{{- $full := include "alloy.fullname" $root -}}
{{- $mount := printf "/etc/alloy/certs/%s" $dest -}}
{{- $upper := upper $dest -}}

{{- /* client/combined Secret */ -}}
{{- $tlsSecretName := "" -}}{{- $created := "" -}}
{{- $caKey := "" -}}{{- $certKey := "" -}}{{- $keyKey := "" -}}
{{- if $t.enabled -}}
{{- if $s.create -}}
{{- $tlsSecretName = default (printf "%s-%s-tls" $full $dest) $s.name -}}
{{- $created = $tlsSecretName -}}
{{- if $s.ca }}{{ $caKey = "ca.crt" }}{{ end -}}
{{- if $s.cert }}{{ $certKey = "tls.crt" }}{{ $keyKey = "tls.key" }}{{ end -}}
{{- else if $s.name -}}
{{- $tlsSecretName = $s.name -}}
{{- $caKey = $s.keys.ca | default "" -}}
{{- $certKey = $s.keys.cert | default "" -}}
{{- $keyKey = $s.keys.key | default "" -}}
{{- end -}}
{{- end -}}

{{- /* CA source */ -}}
{{- $ca := dict -}}
{{- if $t.enabled -}}
{{- if $t.caSecret.name -}}
{{- $ca = dict "kind" "secret" "name" $t.caSecret.name "key" ($t.caSecret.key | default "ca.crt") -}}
{{- else if $t.caConfigMap.name -}}
{{- $ca = dict "kind" "configMap" "name" $t.caConfigMap.name "key" ($t.caConfigMap.key | default "ca.crt") -}}
{{- else if $caKey -}}
{{- $ca = dict "kind" "secret" "name" $tlsSecretName "key" $caKey -}}
{{- else if $g.caSecret.name -}}
{{- $ca = dict "kind" "secret" "name" $g.caSecret.name "key" ($g.caSecret.key | default "ca.crt") -}}
{{- else if $g.caConfigMap.name -}}
{{- $ca = dict "kind" "configMap" "name" $g.caConfigMap.name "key" ($g.caConfigMap.key | default "ca.crt") -}}
{{- end -}}
{{- end -}}
{{- $hasClient := and $tlsSecretName $certKey $keyKey -}}

{{- /* auth */ -}}
{{- $a := $d.auth -}}
{{- $authSecret := "" -}}{{- $createdAuth := "" -}}
{{- $env := list -}}
{{- if ne $a.type "none" -}}
{{- if $a.existingSecret -}}
{{- $authSecret = $a.existingSecret -}}
{{- else -}}
{{- $authSecret = printf "%s-%s-auth" $full $dest -}}
{{- $createdAuth = $authSecret -}}
{{- end -}}
{{- if eq $a.type "basic" -}}
{{- $env = append $env (dict "name" (printf "%s_AUTH_USERNAME" $upper) "secretName" $authSecret "key" (ternary "username" $a.keys.username (ne $createdAuth ""))) -}}
{{- $env = append $env (dict "name" (printf "%s_AUTH_PASSWORD" $upper) "secretName" $authSecret "key" (ternary "password" $a.keys.password (ne $createdAuth ""))) -}}
{{- else if eq $a.type "bearer" -}}
{{- $env = append $env (dict "name" (printf "%s_AUTH_TOKEN" $upper) "secretName" $authSecret "key" (ternary "token" $a.keys.token (ne $createdAuth ""))) -}}
{{- end -}}
{{- end -}}
{{- range $i, $h := $d.secretHeaders -}}
{{- $env = append $env (dict "name" (printf "%s_HEADER_%d" $upper $i) "secretName" $h.secretName "key" $h.key "header" $h.name) -}}
{{- end -}}

dest: {{ $dest }}
tlsEnabled: {{ $t.enabled }}
volumeName: {{ printf "certs-%s" $dest }}
mountPath: {{ $mount }}
ca: {{ toJson $ca }}
caFile: {{ if $ca }}{{ printf "%s/ca.crt" $mount }}{{ end }}
clientSecret: {{ if $hasClient }}{{ toJson (dict "name" $tlsSecretName "certKey" $certKey "keyKey" $keyKey) }}{{ else }}{}{{ end }}
certFile: {{ if $hasClient }}{{ printf "%s/tls.crt" $mount }}{{ end }}
keyFile: {{ if $hasClient }}{{ printf "%s/tls.key" $mount }}{{ end }}
needsVolume: {{ or (not (empty $ca)) $hasClient }}
insecureSkipVerify: {{ and $t.enabled $t.insecureSkipVerify }}
serverName: {{ if $t.enabled }}{{ $t.serverName | default "" | quote }}{{ else }}""{{ end }}
createdTlsSecret: {{ $created | quote }}
createdAuthSecret: {{ $createdAuth | quote }}
authType: {{ $a.type }}
env: {{ toJson $env }}
{{- end -}}

{{/*
Alloy expression for each credential environment variable.
*/}}
{{- define "alloy.envRef" -}}
sys.env({{ toJson . }})
{{- end -}}

{{/*
TLS block body for prometheus.remote_write / loki.write endpoints (tls_config)
and otelcol clients (tls). Only attributes that are actually needed are rendered.
Input: the model from alloy.destinationTls.
*/}}
{{- define "alloy.tlsAttrs" -}}
{{- if .caFile }}
ca_file = {{ toJson .caFile }}
{{- end }}
{{- if .certFile }}
cert_file = {{ toJson .certFile }}
key_file = {{ toJson .keyFile }}
{{- end }}
{{- if .serverName }}
server_name = {{ toJson .serverName }}
{{- end }}
{{- if .insecureSkipVerify }}
insecure_skip_verify = true
{{- end }}
{{- end -}}

{{- define "alloy.hasTlsAttrs" -}}
{{- if or .caFile .certFile .serverName .insecureSkipVerify }}true{{ end -}}
{{- end -}}

{{/*
Inbound OTLP server TLS model.
*/}}
{{- define "alloy.otlpServerTls" -}}
{{- $root := . -}}
{{- $t := .Values.otlp.tls -}}
{{- $s := $t.secret -}}
{{- $name := "" -}}{{- $created := "" -}}{{- $items := list -}}
{{- if $t.enabled -}}
{{- if $s.create -}}
{{- $name = default (printf "%s-otlp-tls" (include "alloy.fullname" $root)) $s.name -}}
{{- $created = $name -}}
{{- $items = list (dict "key" "tls.crt" "path" "tls.crt") (dict "key" "tls.key" "path" "tls.key") -}}
{{- if $t.clientAuth }}{{ $items = append $items (dict "key" "ca.crt" "path" "ca.crt") }}{{ end -}}
{{- else -}}
{{- $name = $s.name -}}
{{- $items = list (dict "key" $s.keys.cert "path" "tls.crt") (dict "key" $s.keys.key "path" "tls.key") -}}
{{- if $t.clientAuth }}{{ $items = append $items (dict "key" $s.keys.ca "path" "ca.crt") }}{{ end -}}
{{- end -}}
{{- end -}}
enabled: {{ $t.enabled }}
secretName: {{ $name | quote }}
createdSecret: {{ $created | quote }}
items: {{ toJson $items }}
mountPath: /etc/alloy/certs/otlp
clientAuth: {{ and $t.enabled $t.clientAuth }}
{{- end -}}
