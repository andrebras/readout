import { useEffect, useState } from "react"
import { createRoot } from "react-dom/client"
import {
  Activity,
  Bell,
  Bug,
  CircleDot,
  Clock3,
  LayoutDashboard,
  ListFilter,
  LogOut,
  Rocket,
  Settings,
} from "lucide-react"
import {
  defaults,
  link,
  useResource,
  type Definition,
  type Filters,
  type Overview,
  type RuleMetric,
  type Session,
} from "./api"
import type { Range } from "./chart"
import { Notice } from "./views/common"
import { AlertEvidenceDrawer, AlertHistory } from "./views/alert_history"
import { Issues, Uptime } from "./views/health"
import { Logs } from "./views/logs"
import { OverviewPage } from "./views/overview"
import { Deployments, TraceDrawer } from "./views/releases"
import { Rules } from "./views/rules"
import { Setup } from "./views/setup"
import "./style.css"

const tabs = [
  { id: "overview", label: "Overview", icon: LayoutDashboard },
  { id: "issues", label: "Errors", icon: Bug },
  { id: "logs", label: "Logs", icon: ListFilter },
  { id: "releases", label: "Deployments", icon: Rocket },
  { id: "uptime", label: "Uptime", icon: Activity },
  { id: "rules", label: "Alert rules", icon: Bell },
  { id: "settings", label: "Setup", icon: Settings },
] as const
type Tab = (typeof tabs)[number]["id"]
const initial = new URLSearchParams(location.search)
function App() {
  const [refresh, setRefresh] = useState(0)
  const session = useResource<Session>("/api/session", 0, refresh)
  const [projectId, setProjectId] = useState(Number(initial.get("project")))
  const [workspaceId, setWorkspaceId] = useState(0)
  const [tab, setTab] = useState<Tab>(tabs.find((item) => item.id === initial.get("view"))?.id || "overview")
  const [filters, setFilters] = useState<Filters>(
    () =>
      Object.fromEntries(Object.entries(defaults).map(([key, value]) => [key, initial.get(key) ?? value])) as Filters,
  )
  const [range, setRange] = useState<Range | undefined>(() => {
    const from = initial.get("from"),
      to = initial.get("to")
    return from && to ? { from, to } : undefined
  })
  const [duration, setDuration] = useState(60)
  const [compare, setCompare] = useState(initial.get("compare") || "")
  const [alert, setAlert] = useState(initial.get("alert")?.match(/^\d+$/)?.[0] || "")
  const [trace, setTrace] = useState(initial.get("trace") || "")
  const [ruleDraft, setRuleDraft] = useState<Definition>()
  const [now, setNow] = useState(() => Date.now())

  const workspaces = session?.data?.workspaces || []
  const preferredWorkspace =
    workspaces.find(
      (item) => item.id === workspaceId || (!workspaceId && item.projects.some((project) => project.id === projectId)),
    ) || workspaces[0]
  const project = preferredWorkspace?.projects.find((item) => item.id === projectId) || preferredWorkspace?.projects[0]
  const relative = { from: new Date(now - duration * 60_000).toISOString(), to: new Date(now).toISOString() }
  const scope = { ...filters, ...(range || relative) }
  const csrf = document.querySelector<HTMLMetaElement>('meta[name="csrf-token"]')?.content
  const canEdit = project?.role === "admin" || project?.role === "editor"

  useEffect(() => {
    if (!project) return
    const params = new URLSearchParams()
    const values = { project: String(project.id), view: tab, ...filters, ...range, compare, trace, alert }
    Object.entries(values).forEach(([key, value]) => {
      if (value) params.set(key, value)
    })
    history.replaceState(null, "", `?${params}`)
  }, [project, tab, filters, range, compare, trace, alert])

  function navigate(next: Tab) {
    setTab(next)
    setAlert("")
    setTrace("")
    if (next !== "rules") setRuleDraft(undefined)
  }

  function switchProject(next: number) {
    setProjectId(next)
    setFilters(defaults)
    setRange(undefined)
    setCompare("")
    navigate("overview")
  }

  function investigate(at: number, status: string) {
    at = Math.floor(at / 60_000) * 60_000
    setRange({ from: new Date(at - 60_000).toISOString(), to: new Date(Math.min(now, at + 120_000)).toISOString() })
    setFilters((previous) => ({ ...previous, status }))
    navigate("logs")
  }

  function openRule() {
    navigate("rules")
    setRuleDraft({ group: "all", operator: "above", threshold: 10, minimum_volume: 0, window: 5, filters })
  }

  function openMetricAlert(metric: RuleMetric) {
    navigate("rules")
    setRuleDraft({
      source: "metrics",
      metric,
      operator: metric === "uptime" ? "below" : "above",
      threshold: metric === "uptime" ? 99 : metric === "p95" ? 500 : 5,
      minimum_volume: 1,
      group: "all",
      window: 5,
      filters,
    })
  }

  const overviewUrl =
    project && (tab === "overview" || tab === "releases") ? link(project.id, "overview", { ...scope, compare }) : null
  const overview = useResource<Overview>(overviewUrl)

  return (
    <div className="app-shell">
      <aside className="sidebar">
        <a href="/" className="brand">
          <img src="/readout.svg" alt="" width="34" height="34" />
          <span>Readout</span>
        </a>
        {preferredWorkspace && (
          <div className="workspace-picker">
            <label htmlFor="workspace">Workspace</label>
            <select
              id="workspace"
              value={preferredWorkspace.id}
              onChange={(event) => {
                setWorkspaceId(Number(event.target.value))
                switchProject(0)
              }}
            >
              {workspaces.map((item) => (
                <option value={item.id} key={item.id}>
                  {item.name}
                </option>
              ))}
            </select>
          </div>
        )}
        <nav aria-label="Readout">
          {tabs.map(({ id, label, icon: Icon }) => (
            <button
              type="button"
              className={tab === id ? "selected" : ""}
              aria-current={tab === id ? "page" : undefined}
              key={id}
              onClick={() => navigate(id)}
            >
              <Icon size={17} />
              {label}
            </button>
          ))}
        </nav>
        <div className="sidebar-footer">
          <div className="user-avatar" aria-hidden="true">
            {session?.data?.user.name[0] || "R"}
          </div>
          <span>{session?.data?.user.name || "Readout"}</span>
          <form action="/session/logout" method="post">
            <input type="hidden" name="authenticity_token" value={csrf} />
            <button type="submit" className="icon-button" aria-label="Sign out">
              <LogOut size={15} />
            </button>
          </form>
        </div>
      </aside>
      <main className="main">
        <div className="topbar">
          <div className="breadcrumbs">
            <span>{preferredWorkspace?.name || "Workspace"}</span>
            <span className="slash">/</span>
            {project && preferredWorkspace ? (
              <select
                aria-label="Project"
                value={project.id}
                onChange={(event) => switchProject(Number(event.target.value))}
              >
                {preferredWorkspace.projects.map((item) => (
                  <option key={item.id} value={item.id}>
                    {item.name}
                  </option>
                ))}
              </select>
            ) : (
              <strong>Projects</strong>
            )}
          </div>
          <div className="top-actions">
            <label className="control environment">
              <CircleDot size={13} />
              <input
                aria-label="Environment"
                value={filters.environment}
                maxLength={63}
                onChange={(event) => setFilters({ ...filters, environment: event.target.value })}
              />
            </label>
            <label className="control time-select">
              <Clock3 size={15} />
              <select
                aria-label="Time range"
                value={range ? "custom" : duration}
                onChange={(event) => {
                  if (event.target.value === "custom") return
                  setRange(undefined)
                  setDuration(Number(event.target.value))
                  setNow(Date.now())
                }}
              >
                {range && <option value="custom">Selected range</option>}
                <option value={15}>Last 15 minutes</option>
                <option value={60}>Last hour</option>
                <option value={360}>Last 6 hours</option>
                <option value={1440}>Last 24 hours</option>
              </select>
            </label>
            <button
              className="secondary refresh"
              onClick={() => {
                setNow(Date.now())
                setRefresh(refresh + 1)
              }}
            >
              Refresh
            </button>
          </div>
        </div>
        <div className="content">
          {session?.error && <Notice error>{session.error}</Notice>}
          {!session && <Notice>Loading workspace…</Notice>}
          {session?.data && !preferredWorkspace && (
            <Notice>Your account has no workspace access. Ask a workspace admin to grant access.</Notice>
          )}
          {preferredWorkspace && !project && tab !== "settings" && (
            <Notice>
              No projects yet. <button onClick={() => navigate("settings")}>Open setup</button>
            </Notice>
          )}
          {project && tab === "overview" && (
            <OverviewPage
              project={project}
              overview={overview}
              range={range || relative}
              filters={filters}
              setFilters={setFilters}
              compare={compare}
              setCompare={setCompare}
              zoom={setRange}
              investigate={investigate}
              openLogs={() => navigate("logs")}
              openTrace={setTrace}
              openRegressionLogs={(service, route, status) => {
                setRange(range || relative)
                setFilters({
                  ...defaults,
                  environment: filters.environment,
                  version: filters.version,
                  service,
                  route,
                  status,
                })
                navigate("logs")
              }}
              onAlert={canEdit ? openMetricAlert : undefined}
            />
          )}
          {project && tab === "issues" && <Issues project={project} scope={scope} openTrace={setTrace} />}
          {project && tab === "uptime" && (
            <Uptime
              project={project}
              scope={scope}
              range={range || relative}
              onAlert={canEdit ? () => openMetricAlert("uptime") : undefined}
            />
          )}
          {project && tab === "logs" && (
            <Logs
              project={project}
              scope={scope}
              filters={filters}
              setFilters={setFilters}
              canEdit={canEdit}
              openTrace={setTrace}
              openRule={openRule}
            />
          )}
          {project && tab === "releases" && (
            <Deployments
              project={project}
              releases={overview?.data?.deployments || []}
              error={overview?.error}
              loading={!overview}
              onSelect={(release, baseline) => {
                setFilters({ ...filters, service: release.service, version: release.version, route: "" })
                setCompare(baseline?.version || "")
                navigate("overview")
              }}
            />
          )}
          {project && tab === "rules" && (
            <>
              <Rules project={project} canEdit={canEdit} initialDraft={ruleDraft} scope={scope} />
              <AlertHistory project={project} onOpen={setAlert} />
            </>
          )}
          {preferredWorkspace && tab === "settings" && (
            <Setup
              key={project?.id ?? preferredWorkspace.id}
              workspace={preferredWorkspace}
              project={project}
              canEdit={canEdit}
              onTrace={(id, environment) => {
                setFilters({ ...filters, environment })
                setTrace(id)
              }}
              onProject={(id) => {
                switchProject(id)
                setRefresh((previous) => previous + 1)
              }}
            />
          )}
        </div>
      </main>
      {project && alert && (
        <AlertEvidenceDrawer
          project={project}
          id={alert}
          close={() => setAlert("")}
          openTrace={(id, environment) => {
            setAlert("")
            setFilters({ ...filters, environment })
            setTrace(id)
          }}
          openLogs={({ from, to, ...selected }) => {
            if (from && to) setRange({ from, to })
            setFilters({ ...defaults, ...selected, environment: selected.environment || "" })
            navigate("logs")
          }}
        />
      )}
      {project && trace && (
        <TraceDrawer project={project} environment={filters.environment} trace={trace} close={() => setTrace("")} />
      )}
    </div>
  )
}

const mount = document.getElementById("readout")
if (mount) createRoot(mount).render(<App />)
