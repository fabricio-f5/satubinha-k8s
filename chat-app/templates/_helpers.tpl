{{- define "chat.name" -}}
chat-app
{{- end }}

{{- define "chat.labels" -}}
app: {{ include "chat.name" . }}
environment: {{ .Values.global.environment  }}
{{- end}}