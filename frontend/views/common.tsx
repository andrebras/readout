import { useEffect, useRef, type ReactNode } from "react"
import { X } from "lucide-react"

export function Notice({ children, error = false }: { children: ReactNode; error?: boolean }) {
  return (
    <div className={error ? "notice error" : "notice"} role={error ? "alert" : "status"}>
      {children}
    </div>
  )
}

export function Heading({ title, detail, action }: { title: string; detail: string; action?: ReactNode }) {
  return (
    <header className="page-heading">
      <div>
        <h1>{title}</h1>
        <p>{detail}</p>
      </div>
      {action}
    </header>
  )
}

export function Field({ label, children }: { label: string; children: ReactNode }) {
  return (
    <label className="field">
      <span>{label}</span>
      {children}
    </label>
  )
}

export function Drawer({ label, close, children }: { label: string; close: () => void; children: ReactNode }) {
  const container = useRef<HTMLDialogElement>(null)
  useEffect(() => {
    const dialog = container.current
    if (!dialog) return
    const focused = document.activeElement
    dialog.showModal()
    return () => {
      dialog.close()
      if (focused instanceof HTMLElement && focused.isConnected) focused.focus()
    }
  }, [])
  return (
    <dialog
      ref={container}
      className="drawer"
      aria-label={label}
      onCancel={(event) => {
        event.preventDefault()
        close()
      }}
      onClick={(event) => {
        if (event.target !== event.currentTarget) return
        const bounds = event.currentTarget.getBoundingClientRect()
        if (
          event.clientX < bounds.left ||
          event.clientX > bounds.right ||
          event.clientY < bounds.top ||
          event.clientY > bounds.bottom
        )
          close()
      }}
    >
      <div className="panel-heading">
        <h2>{label}</h2>
        <button className="icon-button" autoFocus aria-label="Close detail" onClick={close}>
          <X size={20} />
        </button>
      </div>
      {children}
    </dialog>
  )
}

export function AttributeList({ values }: { values: Record<string, string> }) {
  return (
    <dl className="attributes">
      {Object.entries(values).map(([key, value]) => (
        <div key={key}>
          <dt>{key}</dt>
          <dd>{value}</dd>
        </div>
      ))}
    </dl>
  )
}
