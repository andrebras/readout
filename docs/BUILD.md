# Readout build

## First release

- [x] Add Rails, React, PostgreSQL, ClickHouse, and an OTLP Collector for local development.
- [x] Implement the service overview, release comparison, log search, live tail, trace detail, and alert preview.
- [x] Add workspace roles, project/environment ingestion credentials, and audit records for configuration changes.
- [x] Add a synthetic Rails rollout, browser smoke scenario, and integration tests.
- [x] Add the Kubernetes application chart, onboarding diagnostics, and project-specific user grants.
- [x] Run the Compose and Chromium workflow in [GitHub Actions](https://github.com/andrebras/readout/actions).

The first release follows one incident through service health, telemetry, release attribution, and an alert. Readout currently owns the narrow log rule evaluator and calls the same definition for preview and live evaluation. Reconsider HyperDX after verifying a supported self-hosted integration for rule creation, querying, and preview. Deploying both in v0.1 would require another application state store.

## After the local release

- [ ] Install on staging with real OIDC, a private Collector, and Rails web and worker telemetry.
- [ ] Verify notification delivery and recovery in an approved Slack destination. See [staging verification](STAGING.md).
- [ ] Prioritize structured exception grouping, external uptime, and broader worker and runtime charts against the staging replay.
- [ ] Verify production ingest and query capacity, restore and rollback, alert parity, and isolation before taking over paging or onboarding a second company.

## Local verification

The application was exercised with Rails, Chromium, PostgreSQL, ClickHouse, and the OpenTelemetry Collector running as native processes. The demo ingested logs, traces, metrics, and deployment events through OTLP. The browser scenario covered the desktop overview, status filtering, Live Tail, trace and deployment correlation, historical preview, rule creation, and the mobile layout. The automated suite passed 9 tests and 63 assertions, including account isolation, restricted project access, ingestion scope, threshold boundaries, and one transition per alert state change. Helm lint and the Ruby and production JavaScript dependency audits also passed.
