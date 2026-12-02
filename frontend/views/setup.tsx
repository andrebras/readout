import { useState, type FormEvent } from "react"
import { Activity, Code2, Plus, Shield } from "lucide-react"
import { api, link, timeLabel, useResource, type Project, type Workspace } from "../api"
import { Field, Heading, Notice } from "./common"

export function Setup({
  workspace,
  project,
  canEdit,
  onProject,
  onTrace,
}: {
  workspace: Workspace
  project?: Project
  canEdit: boolean
  onProject: (id: number) => void
  onTrace: (trace: string, environment: string) => void
}) {
  const [projectName, setProjectName] = useState("")
  const [repository, setRepository] = useState("")
  const [keyName, setKeyName] = useState("")
  const [environment, setEnvironment] = useState("staging")
  const [key, setKey] = useState<{ id: number; token: string }>()
  const [message, setMessage] = useState("")
  const [error, setError] = useState("")
  const [busy, setBusy] = useState(false)
  const [keysVersion, setKeysVersion] = useState(0)
  const keys = useResource<{ keys: { id: number; name: string; environment: string }[] }>(
    project && canEdit ? link(project.id, "ingest_keys") : null,
    0,
    keysVersion,
  )
  async function createProject(event: FormEvent) {
    event.preventDefault()
    setBusy(true)
    setError("")
    setMessage("")
    try {
      const data = await api<Project>(`/api/workspaces/${workspace.id}/projects`, {
        method: "POST",
        body: JSON.stringify({ name: projectName, repository_url: repository }),
      })
      setProjectName("")
      setRepository("")
      setKey(undefined)
      onProject(data.id)
    } catch (reason) {
      setError(String((reason as Error).message))
    } finally {
      setBusy(false)
    }
  }
  async function createKey(event: FormEvent) {
    event.preventDefault()
    if (!project) return
    setBusy(true)
    setError("")
    setMessage("")
    try {
      setKey(
        await api<{ id: number; token: string }>(link(project.id, "ingest_keys"), {
          method: "POST",
          body: JSON.stringify({ name: keyName, environment }),
        }),
      )
      setKeyName("")
      setKeysVersion((previous) => previous + 1)
    } catch (reason) {
      setError(String((reason as Error).message))
    } finally {
      setBusy(false)
    }
  }
  async function revoke(id: number) {
    if (!project) return
    setBusy(true)
    setError("")
    try {
      await api<void>(link(project.id, `ingest_keys/${id}`), {
        method: "DELETE",
        headers: {
          "X-CSRF-Token": document.querySelector<HTMLMetaElement>('meta[name="csrf-token"]')?.content || "",
        },
      })
      if (key?.id === id) setKey(undefined)
      setMessage("Ingestion credential revoked.")
      setKeysVersion((previous) => previous + 1)
    } catch (reason) {
      setError(String((reason as Error).message))
    } finally {
      setBusy(false)
    }
  }
  return (
    <>
      <Heading title="Setup" detail={workspace.name} />
      {error && <Notice error>{error}</Notice>}
      {message && <Notice>{message}</Notice>}
      <div className="chart-grid setup-grid">
        {workspace.role === "admin" && (
          <section className="panel setup-panel">
            <h2>Create a project</h2>
            <form onSubmit={createProject}>
              <Field label="Project name">
                <input
                  value={projectName}
                  required
                  maxLength={100}
                  onChange={(event) => setProjectName(event.target.value)}
                />
              </Field>
              <Field label="GitHub repository (optional)">
                <input
                  type="url"
                  value={repository}
                  placeholder="https://github.com/acme/store"
                  onChange={(event) => setRepository(event.target.value)}
                />
              </Field>
              <button className="primary" type="submit" disabled={busy}>
                <Plus size={16} /> Create project
              </button>
            </form>
          </section>
        )}
        {project && canEdit && (
          <section className="panel setup-panel">
            <h2>Connect a Collector</h2>
            <p>Issue an ingestion credential for {project.name} and one environment.</p>
            <form onSubmit={createKey}>
              <Field label="Credential name">
                <input value={keyName} required maxLength={100} onChange={(event) => setKeyName(event.target.value)} />
              </Field>
              <Field label="Environment">
                <input
                  value={environment}
                  required
                  maxLength={63}
                  onChange={(event) => setEnvironment(event.target.value)}
                />
              </Field>
              <button className="primary" type="submit" disabled={busy}>
                <Code2 size={16} /> Generate credential
              </button>
            </form>
            {key && (
              <div className="credential">
                <p>Copy this token now. Readout displays it once.</p>
                <code>{key.token}</code>
                <p>Use this as the Collector exporter’s bearer token.</p>
              </div>
            )}
            {keys?.error && <Notice error>{keys.error}</Notice>}
            {!!keys?.data?.keys.length && (
              <div className="key-list">
                <h3>Active credentials</h3>
                {keys.data.keys.map((item) => (
                  <div className="panel-heading" key={item.id}>
                    <span>
                      {item.name} · {item.environment}
                    </span>
                    <button type="button" className="secondary" disabled={busy} onClick={() => revoke(item.id)}>
                      Revoke
                    </button>
                  </div>
                ))}
              </div>
            )}
          </section>
        )}
        {project && (
          <Connection project={project} environment={environment} setEnvironment={setEnvironment} onTrace={onTrace} />
        )}
        {project && workspace.role === "admin" && <ProjectAccess project={project} />}
      </div>
    </>
  )
}

type ConnectionResult = {
  signals: { signal: string; records: number; latest: string }[]
  trace_id: string | null
  example_service: string | null
}

function Connection({
  project,
  environment,
  setEnvironment,
  onTrace,
}: {
  project: Project
  environment: string
  setEnvironment: (value: string) => void
  onTrace: (trace: string, environment: string) => void
}) {
  const [check, setCheck] = useState<{ env: string; version: number }>()
  const connection = useResource<ConnectionResult>(
    check ? link(project.id, "connection", { environment: check.env }) : null,
    0,
    check?.version,
  )
  return (
    <section className="panel setup-panel">
      <h2>Verify telemetry</h2>
      <p>Send a test request to your instrumented app, then check what Readout received in the last 15 minutes.</p>
      <form
        onSubmit={(event) => {
          event.preventDefault()
          setCheck({ env: environment, version: (check?.version || 0) + 1 })
        }}
      >
        <Field label="Check environment">
          <input required value={environment} maxLength={63} onChange={(event) => setEnvironment(event.target.value)} />
        </Field>
        <button className="secondary">
          <Activity size={16} /> Check connection
        </button>
      </form>
      {check && !connection && <Notice>Checking {check.env}…</Notice>}
      {connection?.error && <Notice error>{connection.error}</Notice>}
      {connection?.data && (
        <div className="key-list">
          <h3>Received in {check?.env}</h3>
          {["logs", "traces", "metrics"].map((signal) => {
            const latest = connection.data?.signals.find((item) => item.signal === signal)
            return (
              <div key={signal} className="panel-heading">
                <span>{signal}</span>
                <strong>
                  {latest
                    ? `${Number(latest.records).toLocaleString()} · last at ${timeLabel(latest.latest)} UTC`
                    : "Waiting for data"}
                </strong>
              </div>
            )
          })}
          {connection.data.trace_id ? (
            <button
              className="secondary"
              onClick={() => onTrace(connection.data?.trace_id || "", check?.env || environment)}
            >
              Open correlated trace
            </button>
          ) : (
            <p>Send a log with a trace ID and its matching trace to verify correlation.</p>
          )}
        </div>
      )}
    </section>
  )
}

type Access = { restricted: boolean; members: { id: number; name: string; role: string; grant: string | null }[] }

function ProjectAccess({ project }: { project: Project }) {
  const endpoint = link(project.id, "access")
  const [version, setVersion] = useState(0)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState("")
  const access = useResource<Access>(endpoint, 0, version)

  async function save(
    path: string,
    method: "PATCH" | "PUT",
    values: { restricted: boolean } | { role: string | null },
  ) {
    setBusy(true)
    setError("")
    try {
      await api<Access>(path, { method, body: JSON.stringify(values) })
      setVersion((current) => current + 1)
    } catch (reason) {
      setError(String((reason as Error).message))
    } finally {
      setBusy(false)
    }
  }

  return (
    <section className="panel setup-panel">
      <h2>Project access</h2>
      <p>
        Workspace admins can always access this project. Restrict access to grant individual members a viewer or editor
        role.
      </p>
      {(error || access?.error) && <Notice error>{error || access?.error}</Notice>}
      {access?.data && (
        <>
          <label className="checkbox-field">
            <input
              type="checkbox"
              checked={access.data.restricted}
              disabled={busy}
              onChange={(event) => save(endpoint, "PATCH", { restricted: event.target.checked })}
            />
            <Shield size={15} /> Restrict project access
          </label>
          {access.data.restricted && (
            <div className="key-list">
              {access.data.members
                .filter((member) => member.role !== "admin")
                .map((member) => (
                  <label key={member.id} className="role-row">
                    <span>{member.name}</span>
                    <select
                      aria-label={`Project access for ${member.name}`}
                      disabled={busy}
                      value={member.grant || ""}
                      onChange={(event) =>
                        save(`${endpoint}/${member.id}`, "PUT", { role: event.target.value || null })
                      }
                    >
                      <option value="">No access</option>
                      <option value="viewer">Viewer</option>
                      <option value="editor">Editor</option>
                    </select>
                  </label>
                ))}
            </div>
          )}
        </>
      )}
    </section>
  )
}
