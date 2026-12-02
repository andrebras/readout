import { useState, type FormEvent } from "react"
import { ArrowLeft, Plus } from "lucide-react"
import { api, defaults, filterLabels, link, timeLabel, useResource, type Definition, type Evaluation,
  type Filters, type Project, type Rule, type Scope } from "../api"
import { Field, Heading, Notice } from "./common"

export function Rules({ project, canEdit, initialDraft, scope }: { project: Project; canEdit: boolean; initialDraft?: Definition; scope: Scope }) {
  const [draft, setDraft] = useState(initialDraft)
  const [name, setName] = useState("")
  const [preview, setPreview] = useState<Evaluation[]>()
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState("")
  const [version, setVersion] = useState(0)
  const result = useResource<{ rules: Rule[] }>(link(project.id, "rules"), 15_000, version)
  const editableFilters: (keyof Filters)[] = ["service", "version", "route", "event", "status", "text"]

  function update(definition: Definition) { setDraft(definition); setPreview(undefined); setError("") }

  async function runPreview(event: FormEvent) {
    event.preventDefault()
    if (!draft) return
    setBusy(true); setError("")
    try {
      const response = await api<{ windows: Evaluation[] }>(link(project.id, "rules/preview"), {
        method: "POST", body: JSON.stringify({ definition: draft, to: scope.to })
      })
      setPreview(response.windows)
    } catch (reason) { setError(String((reason as Error).message)) }
    finally { setBusy(false) }
  }

  async function save() {
    if (!draft) return
    setBusy(true); setError("")
    try {
      await api<Rule>(link(project.id, "rules"), { method: "POST", body: JSON.stringify({ name, definition: draft }) })
      setDraft(undefined); setName(""); setPreview(undefined); setVersion(previous => previous + 1)
    } catch (reason) { setError(String((reason as Error).message)) }
    finally { setBusy(false) }
  }

  async function toggle(rule: Rule) {
    setBusy(true); setError("")
    try {
      await api<Rule>(link(project.id, `rules/${rule.id}`), { method: "PATCH", body: JSON.stringify({ enabled: !rule.enabled }) })
      setVersion(previous => previous + 1)
    } catch (reason) { setError(String((reason as Error).message)) }
    finally { setBusy(false) }
  }

  return <>
    <Heading title="Alert rules" detail={project.name} action={canEdit && !draft && <button className="primary" onClick={() => update({
      group: "all", operator: "above", threshold: 10, window: 5, minimum_volume: 0, filters: { ...defaults, environment: scope.environment }
    })}><Plus size={16} /> New rule</button>} />
    {error && <Notice error>{error}</Notice>}
    {draft && <section className="panel rule-editor">
      <button className="text-button" onClick={() => { setDraft(undefined); setPreview(undefined) }}><ArrowLeft size={15} /> Back to rules</button>
      <h2>Configure a log alert</h2>
      <form onSubmit={runPreview}>
        <Field label="Rule name"><input maxLength={100} value={name} placeholder="Throttle spike after deploy" onChange={event => setName(event.target.value)} /></Field>
        <div className="filters rule-fields">
          {editableFilters.map(key => <Field label={filterLabels[key]} key={key}>{key === "status" ?
            <select value={draft.filters.status} onChange={event => update({ ...draft, filters: { ...draft.filters, status: event.target.value } })}>
              <option value="all">Any status</option><option>429</option><option>4xx</option><option>5xx</option>
            </select> : <input value={draft.filters[key]} maxLength={220} placeholder="Any"
              onChange={event => update({ ...draft, filters: { ...draft.filters, [key]: event.target.value } })} />}</Field>)}
          <Field label="Group by"><select value={draft.group} onChange={event => update({ ...draft, group: event.target.value })}>
            <option value="all">No grouping</option><option value="service">Service</option><option value="route">Route</option><option value="event">Event</option>
            <option value="version">Release</option><option value="pod">Pod</option>
          </select></Field>
          <Field label="Condition"><select value={draft.operator} onChange={event => update({ ...draft, operator: event.target.value as Definition["operator"],
            ...(event.target.value === "absent" ? { group: "all", minimum_volume: Math.max(1, draft.minimum_volume) } : {})
          })}><option value="above">Count above threshold</option><option value="absent">No matching logs</option></select></Field>
          <Field label="Threshold"><input type="number" min={0} max={1000000} disabled={draft.operator === "absent"} value={draft.threshold}
            onChange={event => update({ ...draft, threshold: Number(event.target.value) })} /></Field>
          <Field label="Window"><select value={draft.window} onChange={event => update({ ...draft, window: Number(event.target.value) })}>
            {[1, 5, 10, 15, 30].map(window => <option key={window} value={window}>{window} min</option>)}</select></Field>
          <Field label="Minimum logs in scope"><input type="number" min={0} max={1000000} value={draft.minimum_volume}
            onChange={event => update({ ...draft, minimum_volume: Number(event.target.value) })} /></Field>
        </div>
        <div className="actions"><button type="submit" className="secondary" disabled={busy}>Run preview</button>
          <button type="button" className="primary" disabled={busy || !preview || !name.trim()} onClick={save}>Save rule</button></div>
      </form>
      {preview && <div className="preview" aria-live="polite">
        <div className="panel-heading"><h3>Historical evaluation</h3><span>Six windows · UTC</span></div>
        <div className="table-scroll"><table><thead><tr><th>Window ended</th><th>Result</th><th>Matching groups</th></tr></thead>
          <tbody>{preview.map(window => <tr key={window.end_at}>
            <td>{timeLabel(window.end_at)}</td><td><span className={`status ${window.status === "firing" ? "error-status" : ""}`}>{window.status.replaceAll("_", " ")}</span></td>
            <td>{window.groups.map(item => `${item.group || "Unclassified"} (${item.value})`).join(", ") || "—"}</td>
          </tr>)}</tbody></table></div>
      </div>}
    </section>}
    {!draft && <section className="panel data-panel"><div className="panel-heading"><h3>Rules</h3></div>
      {result?.error && <Notice error>{result.error}</Notice>}
      {!result && <Notice>Loading rules…</Notice>}
      {result?.data && !result.data.rules.length && <Notice>No rules yet. Start from Logs or create a rule here.</Notice>}
      {!!result?.data?.rules.length && <div className="table-scroll"><table><thead><tr><th>Rule</th><th>Status</th><th>Last evaluated</th><th>Action</th></tr></thead>
        <tbody>{result.data.rules.map(rule => <tr key={rule.id}><td><strong>{rule.name}</strong><small className="row-detail">{rule.definition.window} min window</small></td>
          <td><span className={`status ${rule.status === "firing" ? "error-status" : ""}`}>{rule.status.replaceAll("_", " ")}</span></td>
          <td>{rule.evaluated_at ? timeLabel(rule.evaluated_at, true) + " UTC" : "—"}</td>
          <td>{canEdit && <button className="secondary" disabled={busy} onClick={() => toggle(rule)}>{rule.enabled ? "Disable" : "Enable"}</button>}</td></tr>)}</tbody></table></div>}
    </section>}
  </>
}
