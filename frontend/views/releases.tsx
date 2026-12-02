import { useState } from "react"
import { ArrowRight, ExternalLink, GitCommitHorizontal } from "lucide-react"
import {
  attributes,
  commitLink,
  link,
  timeLabel,
  timestamp,
  useResource,
  type Project,
  type Release,
  type Span,
} from "../api"
import { AttributeList, Drawer, Heading, Notice } from "./common"

export function TraceDrawer({
  project,
  environment,
  trace,
  close,
}: {
  project: Project
  environment: string
  trace: string
  close: () => void
}) {
  const result = useResource<{ spans: Span[]; deployment?: Release }>(
    link(project.id, `traces/${encodeURIComponent(trace)}`, { environment }),
  )
  const [selected, setSelected] = useState<string>()
  const spans = result?.data?.spans || []
  const first = spans[0]
  const span = spans.find((item) => item.span_id === selected) || first
  const start = first ? timestamp(first.occurred_at) : 0
  const length = Math.max(1, ...spans.map((item) => timestamp(item.occurred_at) - start + Number(item.duration_ms)))
  const revision = span?.version && commitLink(project, span.version)
  const deployment = result?.data?.deployment
  return (
    <Drawer label="Request trace" close={close}>
      <p className="mono trace-id">{trace}</p>
      {!result && <Notice>Loading trace…</Notice>}
      {result?.error && <Notice error>{result.error} The request’s trace may have been sampled or expired.</Notice>}
      {first && (
        <div className="trace-summary">
          <div>
            <span>Operation</span>
            <strong>{first.route || first.name}</strong>
          </div>
          <div>
            <span>Duration</span>
            <strong>{Math.round(length)} ms</strong>
          </div>
          <div>
            <span>Revision</span>
            {revision ? (
              <a href={revision} target="_blank" rel="noreferrer">
                {span?.version.slice(0, 9)} <ExternalLink size={12} />
              </a>
            ) : (
              <strong>{span?.version.slice(0, 9) || "—"}</strong>
            )}
          </div>
          {deployment && (
            <div>
              <span>Deployment</span>
              <strong>
                {deployment.body || "Deployed"} · {timeLabel(deployment.occurred_at)} UTC
              </strong>
            </div>
          )}
        </div>
      )}
      <div className="waterfall">
        {spans.map((item) => (
          <button
            key={item.span_id}
            onClick={() => setSelected(item.span_id)}
            aria-pressed={span?.span_id === item.span_id}
          >
            <span>{item.name}</span>
            <span className="waterfall-track">
              <i
                style={{
                  left: `${(100 * (timestamp(item.occurred_at) - start)) / length}%`,
                  width: `${(100 * Number(item.duration_ms)) / length}%`,
                }}
              />
            </span>
            <span>{Math.round(Number(item.duration_ms))} ms</span>
          </button>
        ))}
      </div>
      {span && <AttributeList values={attributes(span)} />}
    </Drawer>
  )
}

export function Deployments({
  project,
  releases,
  error,
  loading,
  onSelect,
}: {
  project: Project
  releases: Release[]
  error?: string
  loading: boolean
  onSelect: (release: Release, baseline?: Release) => void
}) {
  return (
    <>
      <Heading title="Deployments" detail={project.name} />
      {error && <Notice error>{error}</Notice>}
      {loading && <Notice>Loading deployment events…</Notice>}
      {!loading && !error && !releases.length && (
        <Notice>No deployments in the selected range. Send a deployment event from CI.</Notice>
      )}
      {releases.length > 0 && (
        <section className="panel deployments">
          {releases.map((release, index) => {
            const revision = commitLink(project, release.version)
            const metadata = attributes(release)
            const ciUrl = metadata["readout.rollout.url"]
            const safeCiUrl = ciUrl && /^https:\/\/[^\s]+$/i.test(ciUrl) ? ciUrl : undefined
            return (
              <article key={`${release.occurred_at}-${index}`} className="deployment">
                <div className="deploy-icon">
                  <GitCommitHorizontal size={20} />
                </div>
                <div>
                  <h3>{release.body || "Deployment completed"}</h3>
                  <p>
                    {release.service} · {timeLabel(release.occurred_at, true)} UTC
                  </p>
                </div>
                <span className="status">{metadata["readout.rollout.kind"] || "Deploy"}</span>
                {safeCiUrl && (
                  <a className="text-button" href={safeCiUrl} target="_blank" rel="noreferrer">
                    CI run <ExternalLink size={12} />
                  </a>
                )}
                {revision && (
                  <a className="text-button mono" href={revision} target="_blank" rel="noreferrer">
                    {release.version.slice(0, 9)} <ExternalLink size={12} />
                  </a>
                )}
                {release.version && (
                  <button
                    className="secondary"
                    onClick={() =>
                      onSelect(
                        release,
                        releases
                          .slice(index + 1)
                          .find(
                            (earlier) =>
                              earlier.service === release.service &&
                              earlier.version &&
                              earlier.version !== release.version,
                          ),
                      )
                    }
                  >
                    Investigate <ArrowRight size={14} />
                  </button>
                )}
              </article>
            )
          })}
        </section>
      )}
    </>
  )
}
