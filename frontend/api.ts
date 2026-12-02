import { useEffect, useState } from "react"

export type Project = {
  id: number
  name: string
  repository_url?: string
  role: "admin" | "editor" | "viewer"
  restricted: boolean
}
export type Workspace = { id: number; name: string; role: "admin" | "editor" | "viewer"; projects: Project[] }
export type Session = { user: { name: string }; workspaces: Workspace[] }
export type Filters = {
  environment: string
  service: string
  version: string
  route: string
  pod: string
  severity: string
  event: string
  text: string
  status: string
}
export type Scope = Filters & { from?: string; to?: string }
export type Row = {
  occurred_at: string
  received_at: string
  event_id: string
  service: string
  version: string
  route: string
  pod: string
  status: number
  severity: string
  name: string
  body: string
  trace_id: string
  span_id: string
  attributes: string
}
export type Span = Pick<
  Row,
  | "occurred_at"
  | "service"
  | "version"
  | "route"
  | "pod"
  | "status"
  | "severity"
  | "name"
  | "body"
  | "trace_id"
  | "span_id"
  | "attributes"
> & {
  parent_span_id: string
  duration_ms: number
}
export type Release = Pick<Row, "occurred_at" | "service" | "version" | "body" | "attributes">
export type Sample = {
  bucket: number
  version: string
  requests: number
  errors: number
  throttled: number
  p95: number | null
}
export type Runtime = { bucket: number; pod: string; name: string; bytes: number }
export type RuntimeMetric = { bucket: number; pod: string; name: string; value: number }
export type Job = { bucket: number; queue: string; name: string; value: number }
export type Overview = {
  series: Sample[]
  deployments: Release[]
  releases: string[]
  services: string[]
  memory: Runtime[]
  runtime: RuntimeMetric[]
  jobs: Job[]
  from: string
  to: string
  source: string
}
export type RuleMetric = "error_rate" | "throttle_rate" | "p95" | "gauge" | "uptime"
export type Definition = {
  source?: "logs" | "metrics"
  metric?: RuleMetric
  metric_name?: string
  metric_unit?: string
  destination?: string | null
  group: string
  operator: "above" | "below" | "absent"
  threshold: number
  window: number
  minimum_volume: number
  filters: Filters
}
export type Rule = {
  id: number
  name: string
  definition: Definition
  enabled: boolean
  status: string
  evaluated_at: string | null
}
export type Evaluation = {
  end_at: string
  status: string
  volume: number
  groups: { group: string; value: number; status: string }[]
}

export const defaults: Filters = {
  environment: "production",
  service: "",
  version: "",
  route: "",
  pod: "",
  severity: "",
  event: "",
  text: "",
  status: "all",
}
export const filterLabels: Record<keyof Filters, string> = {
  environment: "Environment",
  service: "Service",
  version: "Release",
  route: "Route",
  pod: "Pod",
  severity: "Severity",
  event: "Event",
  text: "Message",
  status: "HTTP status",
}

export function link(project: number, endpoint: string, values: Record<string, string | undefined> = {}) {
  const params = new URLSearchParams()
  Object.entries(values).forEach(([key, value]) => {
    if (value) params.set(key, value)
  })
  return `/api/projects/${project}/${endpoint}${params.size ? `?${params}` : ""}`
}

export async function api<T>(url: string, options: RequestInit = {}): Promise<T> {
  const csrf = document.querySelector<HTMLMetaElement>('meta[name="csrf-token"]')?.content
  const headers = new Headers(options.headers)
  headers.set("Accept", "application/json")
  if (options.body) {
    headers.set("Content-Type", "application/json")
    if (csrf) headers.set("X-CSRF-Token", csrf)
  }
  const response = await fetch(url, { ...options, headers, credentials: "same-origin", cache: "no-store" })
  const data = await response.json().catch(() => undefined)
  if (!response.ok)
    throw new Error(
      data?.error || (response.status === 404 ? "No matching record found." : `Request failed (${response.status}).`),
    )
  return data as T
}

export function useResource<T>(url: string | null, interval = 0, version = 0) {
  const [result, setResult] = useState<{ url: string; data?: T; error?: string; updated?: number }>()
  useEffect(() => {
    if (!url) return
    const controller = new AbortController()
    let timer: ReturnType<typeof setTimeout> | undefined
    async function load() {
      if (!url) return
      try {
        const data = await api<T>(url, { signal: controller.signal })
        if (!controller.signal.aborted) setResult({ url, data, updated: Date.now() })
      } catch (error) {
        if (!controller.signal.aborted)
          setResult((previous) => ({
            ...(previous?.url === url ? previous : {}),
            url,
            error: error instanceof Error ? error.message : "Request failed.",
          }))
      }
      if (!controller.signal.aborted && interval) timer = setTimeout(load, interval)
    }
    void load()
    return () => {
      controller.abort()
      clearTimeout(timer)
    }
  }, [url, interval, version])
  return result?.url === url ? result : undefined
}

export function timestamp(value: string) {
  return Date.parse(value.includes("T") ? value : value.replace(" ", "T") + "Z")
}

export function timeLabel(value: number | string, seconds = false) {
  const date = new Date(typeof value === "number" ? value : timestamp(value))
  return Number.isFinite(date.valueOf())
    ? date.toLocaleTimeString("en-GB", {
        hour: "2-digit",
        minute: "2-digit",
        ...(seconds ? { second: "2-digit" } : {}),
        timeZone: "UTC",
      })
    : "—"
}

export function attributes(record: { attributes: string }): Record<string, string> {
  try {
    return JSON.parse(record.attributes) as Record<string, string>
  } catch {
    return {}
  }
}

export function commitLink(project: Project, revision: string) {
  return project.repository_url && /^[0-9a-f]{7,64}$/i.test(revision)
    ? `${project.repository_url}/commit/${revision}`
    : undefined
}
