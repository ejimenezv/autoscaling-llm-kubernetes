{{/*
Common labels
*/}}
{{- define "llm-api.labels" -}}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
vLLM Server labels
*/}}
{{- define "llm-api.llmServer.labels" -}}
{{ include "llm-api.labels" . }}
app: vllm-server
component: inference
{{- end }}

{{/*
API Gateway labels
*/}}
{{- define "llm-api.apiGateway.labels" -}}
{{ include "llm-api.labels" . }}
app: api-gateway
component: gateway
{{- end }}
