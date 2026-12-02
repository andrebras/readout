import { useState } from "react"
import { Activity, ArrowDown, Bell, ListFilter, Radio, Search, X } from "lucide-react"
import {
  attributes,
  filterLabels,
  link,
  timeLabel,
  timestamp,
  useResource,
  type Filters,
  type Project,
  type Row,
  type Scope,
} from "../api"
import { Chart, type Point } from "../chart"
import { AttributeList, Drawer, Field, Heading, Notice } from "./common"

export function Logs({
  project,
  scope,
  filters,
  setFilters,
  canEdit,
  openTrace,
  openRule,
}: {
  project: Project
  scope: Scope
  filters: Filters
  setFilters: (filters: Filters) => void
  canEdit: boolean
  openTrace: (trace: string) => void
  openRule: () => void
}) {
  const [live, setLive] = useState(false)
  const [more, setMore] = useState(false)
  const [draft, setDraft] = useState(filters.text)
  const [active, setActive] = useState<Row>()
  const [group, setGroup] = useState("")
  const query = live ? { ...filters, live: "1" } : { ...scope, group }
  const result = useResource<{
    records: Row[]
    server_time: string
    volume?: { bucket: number; value: number }[]
    groups?: { group_name: string; value: number }[]
  }>(link(project.id, "logs", query), live ? 2500 : 0)
  const rows = result?.data?.records || []
  const groups = result?.data?.groups || []
  const volume: Point[] = (result?.data?.volume || []).map((row) => [Number(row.bucket) * 1000, Number(row.value)])
  const latest = rows[0]
  const delay = latest ? Math.max(0, timestamp(latest.received_at) - timestamp(latest.occurred_at)) : undefined

  return (
    <>
      <Heading
        title="Logs"
        detail={project.name}
        action={
          <div className="actions">
            <button
              className={live ? "live active" : "secondary live"}
              aria-pressed={live}
              onClick={() => setLive(!live)}
            >
              <Radio size={16} /> {live ? "Pause live tail" : "Live tail"}
            </button>
            {canEdit && (
              <button className="primary" onClick={openRule}>
                <Bell size={16} /> Create alert
              </button>
            )}
          </div>
        }
      />
      <section className="panel">
        <form
          className="search-bar"
          onSubmit={(event) => {
            event.preventDefault()
            setFilters({ ...filters, text: draft })
          }}
        >
          <Search size={18} />
          <input
            aria-label="Search log messages"
            placeholder="Search log messages"
            value={draft}
            maxLength={220}
            onChange={(event) => setDraft(event.target.value)}
          />
          <button className="secondary" type="submit">
            Search
          </button>
          <button className="secondary" type="button" aria-expanded={more} onClick={() => setMore(!more)}>
            <ListFilter size={15} /> Filters
          </button>
        </form>
        <div className="log-options">
          <div className="segmented" aria-label="HTTP status">
            {[
              ["all", "All logs"],
              ["429", "429"],
              ["4xx", "4xx"],
              ["5xx", "5xx"],
            ].map(([value, name]) => (
              <button
                type="button"
                key={value}
                aria-pressed={filters.status === value}
                onClick={() => setFilters({ ...filters, status: value || "all" })}
              >
                {name}
              </button>
            ))}
          </div>
          <label className="control">
            <span>Group by</span>
            <select disabled={live} value={group} onChange={(event) => setGroup(event.target.value)}>
              <option value="">None</option>
              <option value="route">Route</option>
              <option value="event">Event</option>
              <option value="version">Release</option>
              <option value="service">Service</option>
              <option value="pod">Pod</option>
            </select>
          </label>
        </div>
        {more && (
          <div className="filters extra-filters">
            {(["service", "version", "route", "pod", "severity", "event"] as const).map((key) => (
              <Field key={key} label={filterLabels[key]}>
                <input
                  value={filters[key]}
                  maxLength={220}
                  placeholder="Any"
                  onChange={(event) => setFilters({ ...filters, [key]: event.target.value })}
                />
              </Field>
            ))}
          </div>
        )}
        <div className="filter-chips">
          {(["service", "version", "route", "pod", "severity", "event", "text"] as const)
            .filter((key) => filters[key])
            .map((key) => (
              <button
                key={key}
                className="chip"
                onClick={() => {
                  setFilters({ ...filters, [key]: "" })
                  if (key === "text") setDraft("")
                }}
              >
                {filterLabels[key]} <strong>{filters[key]}</strong>
                <X size={12} />
              </button>
            ))}
        </div>
      </section>
      {result?.error && <Notice error>{result.error}</Notice>}
      {live && (
        <div className="footnote">
          <Radio size={15} /> Following matching arrivals every 2.5 seconds
          {delay !== undefined && ` · last shown event took ${(delay / 1000).toFixed(1)} s to ingest`}
        </div>
      )}
      {groups.length > 0 && (
        <section className="panel group-panel">
          <h3>Top matching groups</h3>
          <div className="filter-chips">
            {groups.map((row) => (
              <button
                key={row.group_name}
                className="chip"
                disabled={!row.group_name}
                onClick={() => setFilters({ ...filters, [group]: row.group_name })}
              >
                {row.group_name || "Unclassified"}
                <strong>{Number(row.value).toLocaleString()}</strong>
              </button>
            ))}
          </div>
        </section>
      )}
      {volume.length > 1 && (
        <section className="panel chart-panel log-volume">
          <div className="panel-heading">
            <h3>Matching log volume</h3>
            <span>Events per minute · UTC</span>
          </div>
          <Chart
            label="Matching log volume by minute"
            unit=""
            series={[{ name: "Logs", points: volume, type: "bar" }]}
          />
        </section>
      )}
      <section className="panel data-panel">
        <div className="panel-heading">
          <h3>Matching events</h3>
          <span>{result?.data ? `${rows.length}${rows.length === 150 ? "+" : ""} shown · UTC` : ""}</span>
        </div>
        {!result && <Notice>Loading events…</Notice>}
        {result?.data && !rows.length && (
          <Notice>No matching logs in this window. Check ingestion or change your filters.</Notice>
        )}
        {rows.length > 0 && (
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  <th>
                    Time <ArrowDown size={11} />
                  </th>
                  <th>Status</th>
                  <th>Event</th>
                  <th>Service</th>
                  <th>Release</th>
                </tr>
              </thead>
              <tbody>
                {rows.map((row) => (
                  <tr key={row.event_id}>
                    <td className="mono">{timeLabel(row.occurred_at, true)}</td>
                    <td>
                      <span
                        className={`status ${row.status >= 500 ? "error-status" : row.status === 429 ? "warning-status" : ""}`}
                      >
                        {row.status || row.severity || "—"}
                      </span>
                    </td>
                    <td>
                      <button className="row-button" onClick={() => setActive(row)}>
                        {row.body || row.name || row.route || "Log event"}
                      </button>
                      {row.route && <small className="row-detail">{row.route}</small>}
                    </td>
                    <td>{row.service}</td>
                    <td className="mono">{row.version.slice(0, 9) || "—"}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>
      {active && (
        <Drawer label="Log event" close={() => setActive(undefined)}>
          <p className="event-text">{active.body || active.name || "Log event"}</p>
          <p className="muted">
            {timeLabel(active.occurred_at, true)} UTC · {active.service} · {active.pod || "No pod recorded"}
          </p>
          {active.trace_id && (
            <button
              className="primary"
              onClick={() => {
                openTrace(active.trace_id)
                setActive(undefined)
              }}
            >
              <Activity size={16} /> Open trace
            </button>
          )}
          <AttributeList values={attributes(active)} />
        </Drawer>
      )}
    </>
  )
}
