{{- define "chat.labels" -}}
app.kubernetes.io/name: satubinha-app-helm
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: Helm
environment: {{ .Values.global.environment | default "dev" }}
{{- end -}}