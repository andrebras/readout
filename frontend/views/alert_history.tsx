import { link, timeLabel, useResource, type Definition, type Project, type Scope } from "../api"
import { Drawer, Notice } from "./common"

type AlertEvent = {
  id: number
  rule_name: string
  group_name: string
  status: string
  value: number
  created_at: string
  delivered_at: string | null
  cancelled_at: string | null
  attempts: number
}
type Sample = {
  event_ref: string
  occurred_at: string
  signal: string
  service: string
  environment: string
  version: string
  route: string
  status: number
  name: string
  body: string
  trace_id: string
  value: number
  metric_count: string
  duration_ms: number
}
type Detail = {
  event: AlertEvent
  evidence: {
    definition: Definition
    window: { from: string; to: string }
    received_by: string
    captured: boolean
    volume: number
    destination?: string
  } | null
  expected_samples: number
  samples: Sample[]
  telemetry_unavailable: boolean
}

export function AlertHistory({ project, onOpen }: { project: Project; onOpen: (id: string) => void }) {
  const result = useResource<{ events: AlertEvent[] }>(link(project.id, "alert_events"), 15_000)
  return (
    <section className="panel data-panel">
      <div className="panel-heading">
        <h3>Alert history</h3>
      </div>
      {!result && <Notice>Loading alert history…</Notice>}
      {result?.error && <Notice error>{result.error}</Notice>}
      {result?.data?.events.length === 0 && <Notice>Firing and recovery events will appear here.</Notice>}
      {!!result?.data?.events.length && (
        <div className="table-scroll">
          <table>
            <thead>
              <tr>
                <th>Rule</th>
                <th>Group</th>
                <th>Outcome</th>
                <th>Recorded · UTC</th>
                <th>Evidence</th>
              </tr>
            </thead>
            <tbody>
              {result.data.events.map((event) => (
                <tr key={event.id}>
                  <td>{event.rule_name}</td>
                  <td>{event.group_name || "Unclassified"}</td>
                  <td>{event.status === "firing" ? "Fired" : "Recovered"}</td>
                  <td className="mono">{timeLabel(event.created_at, true)}</td>
                  <td>
                    <button className="secondary" onClick={() => onOpen(String(event.id))}>
                      View evidence
                    </button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  )
}

function sampleDetail(sample: Sample) {
  if (sample.signal === "traces") return `${Math.round(sample.duration_ms)} ms · related request`
  if (sample.signal === "metrics") {
    return Number(sample.metric_count) ? `${sample.metric_count} observations` : String(sample.value)
  }
  return sample.body || sample.name || "Log event"
}

export function AlertEvidenceDrawer({
  project,
  id,
  close,
  openTrace,
  openLogs,
}: {
  project: Project
  id: string
  close: () => void
  openTrace: (trace: string, environment: string) => void
  openLogs: (scope: Scope) => void
}) {
  const result = useResource<Detail>(link(project.id, `alert_events/${id}`))
  const detail = result?.data
  const evidence = detail?.evidence
  const definition = evidence?.definition
  const group = detail?.event.group_name
  const logScope =
    evidence && definition?.source !== "metrics" && (definition?.group === "all" || group)
      ? {
          ...evidence.definition.filters,
          ...(definition?.group === "all" ? {} : { [evidence.definition.group]: group }),
          ...evidence.window,
        }
      : undefined
  const relation =
    definition?.operator === "above" ? "above" : definition?.operator === "below" ? "below" : "when absent"
  const unit =
    definition?.metric === "p95"
      ? "ms"
      : definition?.metric === "gauge"
        ? definition.metric_unit
        : definition?.source === "metrics"
          ? "%"
          : "events"
  const delivery = detail?.event.delivered_at
    ? "Delivered to Slack"
    : detail?.event.cancelled_at
      ? "Delivery cancelled"
      : detail?.event.attempts
        ? `${detail.event.attempts} delivery attempts`
        : evidence?.destination
          ? "Awaiting delivery"
          : "Readout only"
  return (
    <Drawer label="Alert evidence" close={close}>
      {!result && <Notice>Loading alert evidence…</Notice>}
      {result?.error && <Notice error>{result.error}</Notice>}
      {detail && (
        <>
          <h3>{detail.event.rule_name}</h3>
          <p className="muted">
            {detail.event.status === "firing" ? "Fired" : "Recovered"} · {group || "Unclassified"} · {delivery}
          </p>
          <dl className="attributes">
            <div>
              <dt>Evaluated value</dt>
              <dd>
                {detail.event.value.toLocaleString(undefined, { maximumFractionDigits: 3 })} {unit}
              </dd>
            </div>
            {definition && (
              <div>
                <dt>Condition</dt>
                <dd>
                  {relation} {definition.operator !== "absent" && `${definition.threshold} ${unit || ""}`}
                </dd>
              </div>
            )}
            {evidence && (
              <>
                <div>
                  <dt>Window start</dt>
                  <dd>{evidence.window.from}</dd>
                </div>
                <div>
                  <dt>Window end</dt>
                  <dd>{evidence.window.to}</dd>
                </div>
                <div>
                  <dt>Telemetry received by</dt>
                  <dd>{evidence.received_by}</dd>
                </div>
                <div>
                  <dt>Volume in rule scope</dt>
                  <dd>{evidence.volume}</dd>
                </div>
                {Object.entries(evidence.definition.filters)
                  .filter(([, value]) => value)
                  .map(([field, value]) => (
                    <div key={field}>
                      <dt>{field}</dt>
                      <dd>{value}</dd>
                    </div>
                  ))}
              </>
            )}
          </dl>
          {!evidence && <Notice>This event predates evidence capture.</Notice>}
          {logScope && (
            <button className="secondary" onClick={() => openLogs(logScope)}>
              Explore log window
            </button>
          )}
          {detail.telemetry_unavailable ? (
            <Notice error>Telemetry storage is temporarily unavailable.</Notice>
          ) : evidence && !evidence.captured ? (
            <Notice>Telemetry samples could not be captured at evaluation time.</Notice>
          ) : !!detail.expected_samples && detail.samples.length < detail.expected_samples ? (
            <Notice>Some captured records have expired or are unavailable.</Notice>
          ) : evidence && !detail.expected_samples ? (
            <Notice>No matching records were captured for this group.</Notice>
          ) : null}
          {!!detail.samples.length && (
            <div className="table-scroll">
              <table>
                <thead>
                  <tr>
                    <th>Time · UTC</th>
                    <th>Signal</th>
                    <th>Record</th>
                  </tr>
                </thead>
                <tbody>
                  {detail.samples.map((sample) => (
                    <tr key={sample.event_ref}>
                      <td className="mono">{timeLabel(sample.occurred_at, true)}</td>
                      <td>{sample.signal}</td>
                      <td>
                        <strong>{sample.name || sample.service}</strong>
                        <small className="row-detail">{sampleDetail(sample)}</small>
                        <small className="row-detail">
                          {[sample.route, sample.version, sample.status || ""].filter(Boolean).join(" · ")}
                        </small>
                        {sample.trace_id && (
                          <button className="secondary" onClick={() => openTrace(sample.trace_id, sample.environment)}>
                            Open trace
                          </button>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </>
      )}
    </Drawer>
  )
}
