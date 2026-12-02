# Readout release status

[Release PR](https://github.com/andrebras/readout/pull/1) contains the complete first release in reviewable commits. The pull request is the review and CI boundary.

| Workflow | First release scope |
| --- | --- |
| Connect a project | Workspace users and project roles, project/environment ingestion keys, Collector setup and connection diagnostics |
| Investigate a rollout | Traffic, HTTP 5xx and 429, latency, release comparison, deploy overlays, logs, Live Tail and correlated traces |
| Investigate errors | Group OpenTelemetry exceptions by service, type and normalized application frame, with occurrence counts, release and trace evidence |
| Investigate capacity | Pod memory and limit, CPU, RSS, Ruby heap and GC, container restarts and OOMs, Sidekiq queue age, backlog, failures, retries, throughput and duration |
| Check uptime | OpenTelemetry HTTP probes, endpoint success and failure history, and availability alerts |
| Configure alerts | Log count and absence, request-rate and latency thresholds, gauge and uptime rules, historical preview, editing, and project-scoped Slack destinations |
| Run and verify | Docker Compose, Helm, synthetic demo, Rails integration and Chromium tests, code quality checks and dependency audits |

The Rails API owns the query and alert semantics. The same evaluator is used by the preview and background worker. OpenTelemetry Collector sends OTLP to the scoped ingress. ClickHouse stores telemetry, and PostgreSQL stores access and configuration.

## Readiness

- [x] Deliver the first investigation, alert and project onboarding workflows.
- [x] Implement the remaining error, uptime, runtime and metric alert workflows.
- [x] Add integrated release checks in [GitHub Actions](https://github.com/andrebras/readout/actions). The integration job enforces 70% line and 45% branch coverage for application Ruby code and uploads the report. The quality job runs RuboCop, ESLint, TypeScript, Brakeman, Ruby and npm dependency audits, and Helm validation.

## Deployment verification

- [ ] Install on the target staging environment and verify identity provider sign-in and real Rails web and worker telemetry.
- [ ] Verify Slack firing and recovery in an approved staging destination.
- [ ] Verify peak ingest and query capacity, restore and rollback, alert parity, and isolation before taking over production paging or onboarding a second company.

The code and deployment verification are tracked separately because staging needs the target cluster, credentials, and production-like data. See [staging instructions](STAGING.md).
