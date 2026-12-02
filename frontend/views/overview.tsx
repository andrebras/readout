import { ArrowRight, Bell, GitCommitHorizontal, ListFilter } from "lucide-react"
import { timeLabel, timestamp, type Filters, type Overview, type Project, type RuleMetric } from "../api"
import { Chart, chartColors, type Point, type Range, type Series } from "../chart"
import { Field, Heading, Notice } from "./common"

const charts = [
  { title: "Server error rate", field: "errors", unit: "%", status: "5xx", metric: "error_rate" },
  { title: "Throttled requests", field: "throttled", unit: "%", status: "429", metric: "throttle_rate" },
  { title: "Request latency · p95", field: "p95", unit: " ms", status: "all", metric: "p95" },
  { title: "Request volume", field: "requests", unit: "", status: "all" },
] as const

type OverviewProps = {
  project: Project
  overview?: { data?: Overview; error?: string }
  range: Range
  filters: Filters
  setFilters: (filters: Filters) => void
  compare: string
  setCompare: (compare: string) => void
  zoom: (range: Range) => void
  investigate: (at: number, status: string) => void
  openLogs: () => void
  onAlert?: (metric: RuleMetric) => void
}

export function OverviewPage({
  project,
  overview,
  range,
  filters,
  setFilters,
  compare,
  setCompare,
  zoom,
  investigate,
  openLogs,
  onAlert,
}: OverviewProps) {
  const data = overview?.data
  const sample = data?.series || []
  const releases = data?.releases || []
  const versions = filters.version
    ? [filters.version, ...(compare && compare !== filters.version ? [compare] : [])]
    : Array.from(new Set(sample.map((row) => row.version)))
        .reverse()
        .slice(0, 4)
  const latest = sample.at(-1)?.bucket
  const total = sample.reduce((sum, row) => sum + Number(row.requests), 0)
  const errors = sample.reduce((sum, row) => sum + Number(row.errors), 0)
  const throttled = sample.reduce((sum, row) => sum + Number(row.throttled), 0)
  const cards = [
    { label: "Requests", value: total ? total.toLocaleString("en-US") : "—", meta: "In selected range", tone: "" },
    {
      label: "Server errors",
      value: total ? ((100 * errors) / total).toFixed(2) + "%" : "—",
      meta: total ? `${errors.toLocaleString()} HTTP 5xx` : "No request data",
      tone: errors ? "red" : "",
    },
    {
      label: "Throttled",
      value: total ? ((100 * throttled) / total).toFixed(2) + "%" : "—",
      meta: total ? `${throttled.toLocaleString()} HTTP 429` : "No request data",
      tone: throttled ? "orange" : "",
    },
    {
      label: "Latest deploy",
      value: data?.deployments[0] ? timeLabel(data.deployments[0].occurred_at) : "—",
      meta: data?.deployments[0]?.version.slice(0, 9) || "No deploy in range",
      tone: "",
    },
  ]
  const markers = (data?.deployments || []).map((deploy) => ({
    at: timestamp(deploy.occurred_at),
    label: deploy.version,
  }))
  const ticks = new Set<number>()
  for (let bucket = Math.ceil(Date.parse(range.from) / 60_000) * 60; bucket * 1000 < Date.parse(range.to); bucket += 60)
    ticks.add(bucket)
  const makeSeries = (field: (typeof charts)[number]["field"]): Series[] =>
    versions.map((version, index) => {
      const map = new Map(sample.filter((row) => row.version === version).map((row) => [Number(row.bucket), row]))
      const points: Point[] = [...new Set([...ticks, ...map.keys()])]
        .sort((a, b) => a - b)
        .map((bucket) => {
          const row = map.get(bucket)
          const value = !row
            ? null
            : field === "p95"
              ? row.p95
              : field === "requests"
                ? Number(row.requests)
                : Number(row.requests)
                  ? (100 * Number(row[field])) / Number(row.requests)
                  : null
          return [bucket * 1000, value]
        })
      return {
        name: version || "Unversioned",
        points,
        color: chartColors[index],
        type: field === "requests" ? "bar" : "line",
      }
    })
  const memory = (data?.memory || []).filter((row) => row.pod)
  const pods = Array.from(new Set(memory.map((row) => row.pod))).slice(0, 5)
  const memorySeries: Series[] = pods.flatMap((pod, index) =>
    Array.from(new Set(memory.filter((row) => row.pod === pod).map((row) => row.name))).map((name) => ({
      name: `${pod} · ${name.includes("limit") ? "limit" : name.endsWith(".usage") ? "usage" : "working set"}`,
      points: memory
        .filter((row) => row.pod === pod && row.name === name)
        .map((row) => [Number(row.bucket) * 1000, Number(row.bytes) / 1024 ** 2]),
      color: chartColors[index],
      dashed: name.includes("limit"),
    })),
  )
  const runtime = data?.runtime || []
  const runtimeCharts = [
    { key: "k8s.pod.cpu.usage", label: "Pod CPU usage", unit: " cores", scale: 1 },
    { key: "readout.instance.cpu.utilization", label: "Instance CPU usage", unit: "%", scale: 0.01 },
    { key: "process.memory.usage", label: "Process RSS", unit: " MiB", scale: 1024 ** 2 },
    { key: "ruby.gc.heap.live_slots", label: "Ruby heap live slots", unit: "", scale: 1 },
    { key: "ruby.gc.duration", label: "Ruby GC duration", unit: " s", scale: 1 },
    { key: "k8s.container.restart_count", label: "Container restarts", unit: "", scale: 1 },
    { key: "readout.k8s.container.oom.events", label: "Container OOM events", unit: "", scale: 1 },
  ]
  const jobs = (data?.jobs || []).filter((row) => row.queue)

  const queueCharts = [
    { key: "sidekiq.queue.size", label: "Sidekiq queue depth", unit: "" },
    { key: "latency", label: "Oldest Sidekiq job", unit: " s" },
    { key: "sidekiq.jobs.processed", label: "Sidekiq jobs processed", unit: "/min" },
    { key: "sidekiq.jobs.failed", label: "Sidekiq jobs failed", unit: "/min" },
    { key: "sidekiq.jobs.retried", label: "Sidekiq jobs retried", unit: "/min" },
    { key: "sidekiq.job.duration.p95", label: "Sidekiq job duration · p95", unit: " ms" },
    { key: "solid_queue.queue.ready", label: "Solid Queue ready jobs", unit: "" },
    { key: "solid_queue.queue.oldest_ready_age", label: "Oldest ready Solid Queue job", unit: " s" },
    { key: "solid_queue.queue.failed", label: "Solid Queue unresolved failures", unit: "" },
  ]

  return (
    <>
      <Heading
        title="Service overview"
        detail={project.name}
        action={
          <button className="secondary" onClick={openLogs}>
            <ListFilter size={16} /> Explore logs
          </button>
        }
      />
      <div className="filters overview-filters">
        <Field label="Service">
          <select
            value={filters.service}
            onChange={(event) => {
              setFilters({ ...filters, service: event.target.value })
              setCompare("")
            }}
          >
            <option value="">All services</option>
            {Array.from(new Set([...(data?.services || []), filters.service]))
              .filter(Boolean)
              .map((service) => (
                <option key={service}>{service}</option>
              ))}
          </select>
        </Field>
        <Field label="Release">
          <select
            value={filters.version}
            onChange={(event) => {
              setFilters({ ...filters, version: event.target.value })
              setCompare("")
            }}
          >
            <option value="">All releases</option>
            {Array.from(new Set([...releases, filters.version]))
              .filter(Boolean)
              .map((revision) => (
                <option key={revision} value={revision}>
                  {revision.slice(0, 14)}
                </option>
              ))}
          </select>
        </Field>
        <Field label="Compare with">
          <select value={compare} disabled={!filters.version} onChange={(event) => setCompare(event.target.value)}>
            <option value="">Select a release</option>
            {Array.from(new Set([...releases, compare]))
              .filter((revision) => revision && revision !== filters.version)
              .map((revision) => (
                <option key={revision} value={revision}>
                  {revision.slice(0, 14)}
                </option>
              ))}
          </select>
        </Field>
      </div>
      {overview?.error && <Notice error>{overview.error}</Notice>}
      {!overview && <Notice>Loading service telemetry…</Notice>}
      <div className="stats">
        {cards.map((card) => (
          <article className="stat" key={card.label}>
            <span>{card.label}</span>
            <strong className={card.tone}>{card.value}</strong>
            <small>{card.meta}</small>
          </article>
        ))}
      </div>
      <div className="section-heading">
        <div>
          <h2>Application health</h2>
          <p>{data?.source || "Request telemetry"} · UTC</p>
        </div>
        {versions.length > 0 && (
          <div className="legend">
            {versions.map((version, index) => (
              <span key={version}>
                <i style={{ backgroundColor: chartColors[index] }} />
                {version ? version.slice(0, 9) : "Unversioned"}
              </span>
            ))}
          </div>
        )}
      </div>
      {sample.length === 0 && overview?.data && (
        <Notice>
          No HTTP request data arrived for this selection. Check the environment, service, and time range.
        </Notice>
      )}
      {sample.length > 0 && (
        <div className="chart-grid">
          {charts.map((config) => (
            <section key={config.field} className="panel chart-panel">
              <div className="panel-heading">
                <h3>{config.title}</h3>
                <div className="actions">
                  {"metric" in config && onAlert && (
                    <button
                      className="icon-button"
                      aria-label={`Create alert for ${config.title}`}
                      onClick={() => onAlert(config.metric)}
                    >
                      <Bell size={14} />
                    </button>
                  )}
                  {latest && (
                    <button className="text-button" onClick={() => investigate(latest * 1000, config.status)}>
                      Recent logs <ArrowRight size={14} />
                    </button>
                  )}
                </div>
              </div>
              <Chart
                label={config.title}
                series={makeSeries(config.field)}
                markers={markers}
                range={range}
                unit={config.unit}
                onSelect={(at) => investigate(at, config.status)}
                onZoom={zoom}
              />
            </section>
          ))}
        </div>
      )}
      {markers.length > 0 && (
        <div className="footnote">
          <GitCommitHorizontal size={15} /> {markers.length} deployment {markers.length === 1 ? "marker" : "markers"} in
          range
        </div>
      )}
      {memorySeries.length > 0 && (
        <section className="panel chart-panel runtime">
          <div className="panel-heading">
            <h3>
              {memory.some((row) => row.name.startsWith("readout.instance.")) ? "Memory by instance" : "Pod memory"}
            </h3>
          </div>
          <div className="legend">
            {memorySeries.map((series) => (
              <span key={series.name}>
                <i style={{ backgroundColor: series.color }} />
                {series.name}
              </span>
            ))}
          </div>
          <Chart
            label="Memory usage and limit by instance"
            series={memorySeries}
            markers={markers}
            range={range}
            unit=" MiB"
            onZoom={zoom}
          />
        </section>
      )}
      {runtime.length > 0 && (
        <div className="chart-grid runtime">
          {runtimeCharts
            .filter((config) => runtime.some((row) => row.name === config.key))
            .map((config) => {
              const rows = runtime.filter((row) => row.name === config.key)
              const series: Series[] = Array.from(new Set(rows.map((row) => row.pod)))
                .slice(0, 5)
                .map((pod, index) => ({
                  name: pod,
                  color: chartColors[index],
                  points: rows
                    .filter((row) => row.pod === pod)
                    .map((row) => [Number(row.bucket) * 1000, Number(row.value) / config.scale]),
                }))
              return (
                <section className="panel chart-panel" key={config.key}>
                  <div className="panel-heading">
                    <h3>{config.label}</h3>
                  </div>
                  <div className="legend">
                    {series.map((item) => (
                      <span key={item.name}>
                        <i style={{ backgroundColor: item.color }} />
                        {item.name}
                      </span>
                    ))}
                  </div>
                  <Chart
                    label={config.label}
                    series={series}
                    markers={markers}
                    range={range}
                    unit={config.unit}
                    onZoom={zoom}
                  />
                </section>
              )
            })}
        </div>
      )}
      {jobs.length > 0 && (
        <div className="chart-grid runtime">
          {queueCharts
            .filter((config) => jobs.some((row) => row.name === config.key))
            .map((config) => {
              const plottedQueues = Array.from(
                new Set(jobs.filter((row) => row.name === config.key).map((row) => row.queue)),
              ).slice(0, 5)
              const series: Series[] = plottedQueues.map((queue, index) => ({
                name: queue,
                color: chartColors[index],
                points: jobs
                  .filter((row) => row.queue === queue && row.name === config.key)
                  .map((row) => [Number(row.bucket) * 1000, Number(row.value)]),
              }))
              return (
                <section className="panel chart-panel" key={config.key}>
                  <div className="panel-heading">
                    <h3>{config.label}</h3>
                  </div>
                  <div className="legend">
                    {series.map((item) => (
                      <span key={item.name}>
                        <i style={{ backgroundColor: item.color }} />
                        {item.name}
                      </span>
                    ))}
                  </div>
                  <Chart
                    label={config.label}
                    series={series}
                    markers={markers}
                    range={range}
                    unit={config.unit}
                    onZoom={zoom}
                  />
                </section>
              )
            })}
        </div>
      )}
    </>
  )
}
