{{- define "readout.name" -}}
{{- .Release.Name | trunc 40 | trimSuffix "-" -}}
{{- end -}}

{{- define "readout.selector" -}}
app.kubernetes.io/name: readout
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "readout.container" -}}
image: {{ required "Set image to the built Readout image reference" .Values.image | quote }}
imagePullPolicy: IfNotPresent
env:
  - name: RAILS_ENV
    value: production
  - name: READOUT_HOST
    value: {{ required "Set host to the TLS ingress hostname" .Values.host | quote }}
  - name: READOUT_PUBLIC_URL
    value: {{ printf "https://%s" .Values.host | quote }}
  - name: READOUT_BEHIND_TLS_PROXY
    value: "1"
envFrom:
  - secretRef:
      name: {{ required "Set existingSecret to the Readout configuration Secret" .Values.existingSecret | quote }}
securityContext:
  allowPrivilegeEscalation: false
  capabilities:
    drop: ["ALL"]
  readOnlyRootFilesystem: true
resources: {{ toYaml .Values.resources | nindent 2 }}
volumeMounts:
  - name: tmp
    mountPath: /tmp
  - name: app-tmp
    mountPath: /app/tmp
{{- end -}}

{{- define "readout.pod" -}}
automountServiceAccountToken: false
securityContext:
  runAsNonRoot: true
  runAsUser: 10001
  runAsGroup: 10001
  fsGroup: 10001
  seccompProfile:
    type: RuntimeDefault
volumes:
  - name: tmp
    emptyDir:
      sizeLimit: 256Mi
  - name: app-tmp
    emptyDir:
      sizeLimit: 128Mi
{{- end -}}
