# Readout release status

[PR #1](https://github.com/andrebras/readout/pull/1) shipped the first working application to `main`. Its automated checks exercised the Compose setup, a synthetic Rails rollout, and the browser workflow. The table records the current product boundary so a passing build can be evaluated against the intended scope. [Release CI](https://github.com/andrebras/readout/actions/runs/46890971895)

| Workflow | In `main` | Open work |
| --- | --- | --- |
| Connect a project | Workspace users and project roles, ingestion credentials, Collector configuration, and connection diagnostics | Guided setup for Rails structured logs, Sidekiq metrics, and infrastructure metrics |
| Investigate a rollout | Requests, HTTP `5xx` and `429`, p95, release comparison with ranked route changes and release-specific errors, deploy overlays, live and historical logs, and correlated trace detail | p50 and p99 latency, saved investigation views, and grouping logs by custom attributes such as throttle rule |
| Investigate errors | Exceptions grouped by service, type, and normalized application frame, with first and last occurrence and trace evidence | Mute and resolve controls |
| Investigate runtime and workers | Pod working set and limit, CPU usage, RSS, Ruby heap and GC, restarts and OOM events, and Sidekiq queue-level metrics | CPU throttling and job-class drilldowns |
| Check uptime | OpenTelemetry HTTP probe input, endpoint history, and availability alerts | Verify probes and ingestion from an independent network in staging |
| Configure alerts | Log count and absence, HTTP rate and latency thresholds, gauges, uptime, historical preview, edit, firing and recovery, alert history with captured evidence and delivery outcomes, and project-scoped Slack routing | Sample events in previews, alert-level mute and reminders, test delivery, and delivery tests. Add log rates, distinct counts, and numeric aggregations when rollout cases require them. |
| Run and verify | Docker Compose, Helm, synthetic demo, Rails integration and Chromium checks, and code-quality and dependency audits | Real-data acceptance, load and failover verification, and the two-backend OTLP portability check |

## Continuous integration

`bin/ci` is the one command for CI, locally and on GitHub Actions. It has two groups, and `bin/ci quality` or `bin/ci integration` runs only one of them.

- **quality** runs RuboCop, Brakeman, bundler-audit, the Zeitwerk autoloading check, frontend lint, TypeScript, `npm audit` for production packages, and `helm lint` and `helm template` on the chart.
- **integration** runs `bin/integration`. It starts the Compose stack, runs the Rails tests with the coverage minimum against a separate test database, copies the report to `coverage/`, and drives the demo in Chromium. The stack always stops and its volumes are removed at the end.

Locally, `bin/integration` runs as its own Compose project (`readout-ci`) on ports 13000, 14317 and 14318, so it never touches a running demo or its data. A missing tool (Node, Helm, Docker, Python or Playwright) fails the run with an install hint. The GitHub `quality` job runs `bin/ci quality`. The `integration` job runs `bin/integration` directly, because that job does not set up Ruby.

## Deployment verification

- [ ] Install on the target staging environment and verify identity provider sign-in and real Rails web and worker telemetry.
- [ ] Send the same OpenTelemetry rollout to Readout and another OTLP backend. Verify that both identify a `429` by release and open the corresponding trace.
- [ ] Verify Slack firing and recovery in an approved staging destination.
- [ ] Verify peak ingest and query capacity, restore and rollback, alert parity, and workspace isolation before relying on the system for production paging.

See [staging instructions](STAGING.md).

## Release comparison

Open **Deployments** and investigate a release to compare it with the most recent earlier deployment visible for the same service. You can also choose two releases in **Overview**. Readout compares the same environment and time range using HTTP request histograms. Each route needs at least 20 requests on both releases. It highlights rises of at least one percentage point in server errors when they account for at least two additional errors, latency rises of at least 25% and 50 milliseconds at p95, and increases in throttling separately. Error groups are compared within the window, with a seven-day lookback for previously seen errors.

## Alert evidence

Open **Alert rules → Alert history** to inspect a firing or recovery event. Slack notifications link to the same event. Readout records the original rule, evaluated value, group and time window. It saves references to up to five sampled records per signal for the evaluated group. HTTP metric alerts can include related request traces for context. Log and metric records retain the normal ClickHouse expiration period, so the alert summary can outlast its samples.
