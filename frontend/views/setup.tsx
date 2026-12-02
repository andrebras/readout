import { useEffect, useState, type FormEvent } from "react"
import { Code2, Plus } from "lucide-react"
import { api, link, useResource, type Project, type Workspace } from "../api"
import { Field, Heading, Notice } from "./common"

export function Setup({ workspace, project, canEdit, onProject }: {
  workspace: Workspace; project?: Project; canEdit: boolean; onProject: (id: number) => void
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
    project && canEdit ? link(project.id, "ingest_keys") : null, 0, keysVersion
  )
  async function createProject(event: FormEvent) {
    event.preventDefault(); setBusy(true); setError(""); setMessage("")
    try {
      const data = await api<Project>(`/api/workspaces/${workspace.id}/projects`, { method: "POST", body: JSON.stringify({ name: projectName, repository_url: repository }) })
      setProjectName(""); setRepository(""); setKey(undefined); onProject(data.id)
    } catch (reason) { setError(String((reason as Error).message)) }
    finally { setBusy(false) }
  }
  async function createKey(event: FormEvent) {
    event.preventDefault(); if (!project) return
    setBusy(true); setError(""); setMessage("")
    try {
      setKey(await api<{ id: number; token: string }>(link(project.id, "ingest_keys"), { method: "POST", body: JSON.stringify({ name: keyName, environment }) }))
      setKeyName(""); setKeysVersion(previous => previous + 1)
    } catch (reason) { setError(String((reason as Error).message)) }
    finally { setBusy(false) }
  }
  async function revoke(id: number) {
    if (!project) return
    setBusy(true); setError("")
    try {
      await api<void>(link(project.id, `ingest_keys/${id}`), { method: "DELETE", headers: {
        "X-CSRF-Token": document.querySelector<HTMLMetaElement>('meta[name="csrf-token"]')?.content || ""
      } })
      if (key?.id === id) setKey(undefined)
      setMessage("Ingestion credential revoked.")
      setKeysVersion(previous => previous + 1)
    } catch (reason) { setError(String((reason as Error).message)) }
    finally { setBusy(false) }
  }
  useEffect(() => { setKey(undefined); setMessage(""); setError("") }, [project?.id])
  return <>
    <Heading title="Setup" detail={workspace.name} />
    {error && <Notice error>{error}</Notice>}{message && <Notice>{message}</Notice>}
    <div className="chart-grid setup-grid">
      {workspace.role === "admin" && <section className="panel setup-panel"><h2>Create a project</h2>
        <form onSubmit={createProject}><Field label="Project name"><input value={projectName} required maxLength={100} onChange={event => setProjectName(event.target.value)} /></Field>
          <Field label="GitHub repository (optional)"><input type="url" value={repository} placeholder="https://github.com/acme/store" onChange={event => setRepository(event.target.value)} /></Field>
          <button className="primary" type="submit" disabled={busy}><Plus size={16} /> Create project</button>
        </form></section>}
      {project && canEdit && <section className="panel setup-panel"><h2>Connect a Collector</h2><p>Issue an ingestion credential for {project.name} and one environment.</p>
        <form onSubmit={createKey}><Field label="Credential name"><input value={keyName} required maxLength={100} onChange={event => setKeyName(event.target.value)} /></Field>
          <Field label="Environment"><input value={environment} required maxLength={63} onChange={event => setEnvironment(event.target.value)} /></Field>
          <button className="primary" type="submit" disabled={busy}><Code2 size={16} /> Generate credential</button>
        </form>
        {key && <div className="credential"><p>Copy this token now. Readout displays it once.</p><code>{key.token}</code>
          <p>Use this as the Collector exporter’s bearer token.</p></div>}
        {keys?.error && <Notice error>{keys.error}</Notice>}
        {!!keys?.data?.keys.length && <div className="key-list"><h3>Active credentials</h3>
          {keys.data.keys.map(item => <div className="panel-heading" key={item.id}><span>{item.name} · {item.environment}</span>
            <button type="button" className="secondary" disabled={busy} onClick={() => revoke(item.id)}>Revoke</button></div>)}</div>}
      </section>}
      {!canEdit && <Notice>Project setup requires editor or admin access.</Notice>}
    </div>
  </>
}
