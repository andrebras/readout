# Readout: guide for coding agents

Readout is a self-hosted observability app for Rails teams. It ingests logs, metrics and traces over OTLP (the OpenTelemetry Protocol), stores telemetry in ClickHouse and configuration in PostgreSQL, and shows them in a React interface served by Rails 8.1. Read [README.md](README.md) for what it does, and [CONTRIBUTING.md](CONTRIBUTING.md) for the full contributor rules. This file is the short version.

## Project map

```
app/controllers/   ingest (OTLP endpoint), sessions (OIDC and demo sign-in), projects,
                   telemetry (queries), rules (alerts), readout (serves the UI)
app/models/        workspaces, memberships, projects, project grants, ingest keys,
                   alert rules and their state, audit events
app/services/      ClickHouse client, OTLP batch parsing, telemetry queries,
                   log and metric rule evaluation, Slack destinations and delivery
frontend/          React and TypeScript UI, built with Vite; views/ has one file per screen
config/            Rails configuration; initializers/ has OIDC and the OTLP body middleware
db/                PostgreSQL migrations and demo seeds
infra/             ClickHouse schema (clickhouse.sql) and OpenTelemetry Collector examples
charts/readout/    Helm chart for Kubernetes installs
lib/tasks/         readout:tick (alert worker), readout:grant and readout:revoke
script/            demo telemetry, deployment events and the browser smoke test
test/              Rails tests by area (controllers, services, integration), run with bin/rails test
docs/              release tracker (BUILD.md) and staging guide (STAGING.md)
```

## Commands

- `docker compose up --build --wait`, then `python3 script/sample_telemetry.py`: run the demo at http://127.0.0.1:3000.
- `bin/ci`: run every check that CI (continuous integration) runs. It must pass before a pull request is opened.
- Single checks: `npm run lint`, `npm run typecheck`, `npm run format:check`, `.venv/bin/ruff check script`, `bin/rubocop`, `bin/brakeman --no-pager`. Fix formatting with `npm run format` (Prettier) and `.venv/bin/ruff format script` (Ruff, installed by `bin/ci quality`). `bin/ci quality` runs only the fast checks, and `bin/ci integration` runs the Compose stack with the Rails and browser tests ([CONTRIBUTING.md](CONTRIBUTING.md#check-your-change)).

## Rules that matter here

- Every query, mutation and diagnostic must stay inside the signed-in user's workspace and project. Find projects through `Project.accessible_to(current_user)`, never `Project.find`, and filter ClickHouse queries by `project_id`. A change to query scope or authorization needs a test that covers the workspace and project boundary.
- Ingestion credentials are stored only as SHA-256 digests. Never log or return a raw credential or a Slack webhook URL.
- Telemetry is application data. Use only synthetic or redacted data in tests, fixtures, screenshots and examples.
- Update the README or `docs/` when setup, configuration or user-facing behaviour changes.

## Working conventions

- Branch from `main` and open a pull request. Never push to `main`.
- Keep pull requests small: about 100 changed lines of real code, never over 400 (tests, docs and generated files excluded). Split larger work into stacked pull requests that link each other.
- One change per commit. Subjects are short imperative sentences with a capital letter and no full stop, matching the existing history.
- Fill in the pull request template: Summary, Why, What changed, How it was tested, Notes for the reviewer.
- Do not add a changelog line to every pull request. Add one under "Unreleased" in `CHANGELOG.md` only in the pull request that completes a change users or operators will notice; in a stack, only the last pull request adds it.
- Readout has no versions or releases yet. Do not add version numbers.
- Write docs and pull requests in simple, short, full sentences, and explain every acronym the first time.
