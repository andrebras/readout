import { link, useResource, type Project } from "../api"
import { Notice } from "./common"

type Exposure = { requests: number; error_rate: number; throttle_rate: number; p95: number | null }
type Finding = "errors" | "latency" | "throttling"
type RouteChange = { service: string; route: string; baseline: Exposure; candidate: Exposure; findings: Finding[] }
type ErrorChange = {
  service: string
  type: string
  frame: string
  candidate_count: string
  seen_before: boolean
  sample_trace_id: string
}
type Comparison = {
  routes: RouteChange[]
  errors: ErrorChange[]
  comparable_routes: number
  skipped_routes: number
  minimum_requests: number
  history_days: number
}

const labels: Record<Finding, string> = { errors: "More 5xx", latency: "Slower p95", throttling: "More 429" }
const percent = (value: number) => value.toFixed(1) + "%"
const latency = (value: number | null) => (value === null ? "—" : Math.round(value) + " ms")

export function ReleaseFindings({
  project,
  query,
  openLogs,
  openTrace,
}: {
  project: Project
  query: Record<string, string>
  openLogs: (service: string, route: string, status: string) => void
  openTrace: (id: string) => void
}) {
  const result = useResource<Comparison>(link(project.id, "regressions", query))
  const report = result?.data
  return (
    <section className="panel data-panel">
      <div className="panel-heading">
        <h3>Release findings</h3>
      </div>
      {!result && <Notice>Comparing routes and error groups…</Notice>}
      {result?.error && <Notice error>{result.error}</Notice>}
      {report && (
        <>
          <p className="muted release-summary">
            {report.comparable_routes} comparable routes · minimum {report.minimum_requests} requests per release
            {report.skipped_routes > 0 && ` · ${report.skipped_routes} with insufficient traffic`}
          </p>
          {!report.comparable_routes && (
            <Notice>Waiting for request metrics from both releases in the selected window.</Notice>
          )}
          {!!report.comparable_routes && !report.routes.length && (
            <Notice>No route changes crossed the detection thresholds.</Notice>
          )}
          {!!report.routes.length && (
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th>Route</th>
                    <th>Requests</th>
                    <th>5xx</th>
                    <th>429</th>
                    <th>p95</th>
                    <th>Findings</th>
                  </tr>
                </thead>
                <tbody>
                  {report.routes.map(({ service, route, candidate, baseline, findings }) => (
                    <tr key={JSON.stringify([service, route])}>
                      <td>
                        <strong className="mono">{route}</strong>
                        <small className="row-detail">{service}</small>
                      </td>
                      <td>
                        {baseline.requests} → {candidate.requests}
                      </td>
                      <td>
                        {percent(baseline.error_rate)} → {percent(candidate.error_rate)}
                      </td>
                      <td>
                        {percent(baseline.throttle_rate)} → {percent(candidate.throttle_rate)}
                      </td>
                      <td>
                        {latency(baseline.p95)} → {latency(candidate.p95)}
                      </td>
                      <td>
                        <div className="actions">
                          {findings.map((item) => (
                            <button
                              key={item}
                              className="secondary"
                              onClick={() =>
                                openLogs(
                                  service,
                                  route,
                                  item === "errors" ? "5xx" : item === "throttling" ? "429" : "all",
                                )
                              }
                            >
                              {labels[item]}
                            </button>
                          ))}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
          {!!report.errors.length && (
            <>
              <div className="panel-heading">
                <h3>Errors observed only on the selected release</h3>
                <span>{report.history_days}-day lookback</span>
              </div>
              <div className="table-scroll">
                <table>
                  <thead>
                    <tr>
                      <th>Error group</th>
                      <th>Occurrences</th>
                      <th>History</th>
                      <th>Evidence</th>
                    </tr>
                  </thead>
                  <tbody>
                    {report.errors.map((error) => (
                      <tr key={JSON.stringify([error.service, error.type, error.frame])}>
                        <td>
                          <strong>{error.type}</strong>
                          <small className="row-detail">
                            {error.service} {error.frame}
                          </small>
                        </td>
                        <td>{error.candidate_count}</td>
                        <td>{Number(error.seen_before) ? "Seen previously" : "New in lookback"}</td>
                        <td>
                          {error.sample_trace_id && (
                            <button className="secondary" onClick={() => openTrace(error.sample_trace_id)}>
                              Open trace
                            </button>
                          )}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </>
          )}
        </>
      )}
    </section>
  )
}
