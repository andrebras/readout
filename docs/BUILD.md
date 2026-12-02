# Readout release status

[PR #1](https://github.com/andrebras/readout/pull/1) shipped the first working application to `main`. Its automated checks exercised the Compose setup, a synthetic Rails rollout, and the browser workflow. The table records the current product boundary so a passing build can be evaluated against the intended scope. [Release CI](https://github.com/andrebras/readout/actions/runs/46890971895)

| Workflow | In `main` | Open work |
| --- | --- | --- |
| Connect a project | Workspace users and project roles, ingestion credentials, Collector configuration, and connection diagnostics | Guided setup for Rails structured logs, Sidekiq metrics, and infrastructure metrics |
| Investigate a rollout | Requests, HTTP `5xx` and `429`, p95, release comparison, deploy overlays, live and historical logs, and correlated trace detail | p50 and p99 latency, route ranking by impact, saved investigation views, and grouping logs by custom attributes such as throttle rule |
| Investigate errors | Exceptions grouped by service, type, and normalized application frame, with first and last occurrence and trace evidence | Mute and resolve controls |
| Investigate runtime and workers | Pod working set and limit, CPU usage, RSS, Ruby heap and GC, restarts and OOM events, and Sidekiq queue-level metrics | CPU throttling and job-class drilldowns |
| Check uptime | OpenTelemetry HTTP probe input, endpoint history, and availability alerts | Verify probes and ingestion from an independent network in staging |
| Configure alerts | Log count and absence, HTTP rate and latency thresholds, gauges, uptime, historical preview, edit, firing and recovery, and project-scoped Slack routing | Sample events in previews, alert-level mute and reminders, test delivery, and visible delivery state. Add log rates, distinct counts, and numeric aggregations when rollout cases require them. |
| Run and verify | Docker Compose, Helm, synthetic demo, Rails integration and Chromium checks, and code-quality and dependency audits | Real-data acceptance, load and failover verification, and the two-backend OTLP portability check |

## Deployment verification

- [ ] Install on the target staging environment and verify identity provider sign-in and real Rails web and worker telemetry.
- [ ] Send the same OpenTelemetry rollout to Readout and another OTLP backend. Verify that both identify a `429` by release and open the corresponding trace.
- [ ] Verify Slack firing and recovery in an approved staging destination.
- [ ] Verify peak ingest and query capacity, restore and rollback, alert parity, and workspace isolation before relying on the system for production paging.

See [staging instructions](STAGING.md).
