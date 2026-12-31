{{- define "rr.host" -}}
{{ .Release.Name }}-{{ .Values.stage }}.{{ .Values.rootDomain }}
{{- end }}
