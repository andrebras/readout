import { Activity, Bell, ExternalLink } from "lucide-react"
import { commitLink, link, timeLabel, useResource, type Project, type Scope } from "../api"
import { Chart, chartColors, type Point, type Range, type Series } from "../chart"
import { Heading, Notice } from "./common"

type Issue = {
  service: string
  type: string
  frame: string
  occurrences: number
  first_seen: string
  last_seen: string
  latest_version: string
  message: string
  sample_trace_id: string
}

export function Issues({
  project,
  scope,
  openTrace,
}: {
  project: Project
  scope: Scope
  openTrace: (id: string) => void
}) {
  const result = useResource<{ issues: Issue[] }>(link(project.id, "issues", scope))
  const issues = result?.data?.issues || []
  return (
    <>
      <Heading title="Errors" detail={project.name} />
      {result?.error && <Notice error>{result.error}</Notice>}
      {!result && <Notice>Loading error groups…</Notice>}
      {result?.data && !issues.length && (
        <Notice>
          No grouped exceptions in this range. Readout groups OpenTelemetry exception events and logs with an exception
          type.
        </Notice>
      )}
      {issues.length > 0 && (
        <section className="panel data-panel">
          <div className="panel-heading">
            <h3>Error groups</h3>
            <span>First and last seen in selected range · UTC</span>
          </div>
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th>Exception and application frame</th>
                  <th>Occurrences</th>
                  <th>Last seen</th>
                  <th>Release</th>
                  <th>Evidence</th>
                </tr>
              </thead>
              <tbody>
                {issues.map((issue) => {
                  const revision = commitLink(project, issue.latest_version)
                  return (
                    <tr key={JSON.stringify([issue.service, issue.type, issue.frame])}>
                      <td>
                        <strong>{issue.type}</strong>
                        <small className="row-detail mono">{issue.frame || issue.service}</small>
                        {issue.message && <small className="row-detail">{issue.message}</small>}
                      </td>
                      <td>
                        {Number(issue.occurrences).toLocaleString()}
                        <small className="row-detail">First {timeLabel(issue.first_seen, true)}</small>
                      </td>
                      <td className="mono">{timeLabel(issue.last_seen, true)}</td>
                      <td>
                        {revision ? (
                          <a href={revision} target="_blank" rel="noreferrer" className="text-button mono">
                            {issue.latest_version.slice(0, 9)} <ExternalLink size={12} />
                          </a>
                        ) : (
                          <span className="mono">{issue.latest_version.slice(0, 9) || "—"}</span>
                        )}
                      </td>
                      <td>
                        {issue.sample_trace_id ? (
                          <button className="secondary" onClick={() => openTrace(issue.sample_trace_id)}>
                            <Activity size={14} /> Open trace
                          </button>
                        ) : (
                          "—"
                        )}
                      </td>
                    </tr>
                  )
                })}
              </tbody>
            </table>
          </div>
        </section>
      )}
    </>
  )
}

type Check = { bucket: number; endpoint: string; checks: number; successes: number; status: number }

export function Uptime({
  project,
  scope,
  range,
  onAlert,
}: {
  project: Project
  scope: Scope
  range: Range
  onAlert?: () => void
}) {
  const result = useResource<{ checks: Check[] }>(
    link(project.id, "uptime", { environment: scope.environment, ...range }),
  )
  const checks = result?.data?.checks || []
  const byEndpoint = new Map<string, Check[]>()
  for (const row of checks) {
    const rows = byEndpoint.get(row.endpoint) || []
    rows.push(row)
    byEndpoint.set(row.endpoint, rows)
  }
  const series: Series[] = [...byEndpoint].slice(0, 5).map(([endpoint, rows], index) => {
    const values = new Map(rows.map((row) => [Number(row.bucket), row]))
    const points: Point[] = []
    for (
      let bucket = Math.floor(Date.parse(range.from) / 60_000) * 60;
      bucket * 1000 < Date.parse(range.to);
      bucket += 60
    ) {
      const row = values.get(bucket)
      points.push([
        bucket * 1000,
        row && Number(row.checks) ? (100 * Number(row.successes)) / Number(row.checks) : null,
      ])
    }
    return { name: endpoint, color: chartColors[index], points }
  })
  return (
    <>
      <Heading
        title="Uptime"
        detail={project.name}
        action={
          onAlert && (
            <button className="primary" onClick={onAlert}>
              <Bell size={16} /> Create uptime alert
            </button>
          )
        }
      />
      {result?.error && <Notice error>{result.error}</Notice>}
      {!result && <Notice>Loading uptime checks…</Notice>}
      {result?.data && !checks.length && (
        <Notice>
          No probe results in this range. Connect an OpenTelemetry HTTP Check Receiver from outside the application’s
          network.
        </Notice>
      )}
      {checks.length > 0 && (
        <>
          <section className="panel chart-panel">
            <div className="panel-heading">
              <h3>Successful checks</h3>
              <span>HTTP 2xx · observed checks · UTC</span>
            </div>
            <div className="legend">
              {series.map((item) => (
                <span key={item.name}>
                  <i style={{ backgroundColor: item.color }} />
                  {item.name}
                </span>
              ))}
            </div>
            <Chart series={series} range={range} unit="%" label="Uptime by endpoint" maximum={100} />
          </section>
          <section className="panel data-panel">
            <div className="panel-heading">
              <h3>Endpoints</h3>
            </div>
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th>Endpoint</th>
                    <th>Success rate</th>
                    <th>Checks</th>
                    <th>Last HTTP result</th>
                    <th>Last checked</th>
                  </tr>
                </thead>
                <tbody>
                  {[...byEndpoint].map(([endpoint, rows]) => {
                    const count = rows.reduce((total, row) => total + Number(row.checks), 0)
                    const successes = rows.reduce((total, row) => total + Number(row.successes), 0)
                    const latest = rows.at(-1)
                    const status = Number(latest?.status ?? 0)
                    const stale = latest && Date.parse(range.to) - Number(latest.bucket) * 1000 > 150_000
                    return (
                      <tr key={endpoint}>
                        <td className="mono">{endpoint}</td>
                        <td>{((100 * successes) / count).toFixed(2)}%</td>
                        <td>{count}</td>
                        <td>
                          <span className={`status ${status < 200 || status >= 300 ? "error-status" : ""}`}>
                            {status || "Connection failed"}
                          </span>
                          {stale && <small className="row-detail">No recent checks in range</small>}
                        </td>
                        <td className="mono">{latest && timeLabel(Number(latest.bucket) * 1000)}</td>
                      </tr>
                    )
                  })}
                </tbody>
              </table>
            </div>
          </section>
        </>
      )}
    </>
  )
}
