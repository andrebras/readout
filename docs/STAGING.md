# Readout staging

The repository includes a demonstration stack for local use. A staging installation uses the same Readout image with production Rails settings, its own PostgreSQL and ClickHouse databases, and a private Collector.

## Configure

- Set `RAILS_ENV=production`, `SECRET_KEY_BASE`, `READOUT_HOST`, `READOUT_PUBLIC_URL`, `DATABASE_URL`, `CLICKHOUSE_URL`, `CLICKHOUSE_DATABASE` if it differs from `readout`, `CLICKHOUSE_USER`, and `CLICKHOUSE_PASSWORD` through the deployment’s configuration and secret store. Set `READOUT_BEHIND_TLS_PROXY=1` when a trusted ingress terminates HTTPS. Keep the application and database network paths private. Use separate database migration, telemetry writer and telemetry reader roles where possible. Execute `infra/clickhouse.sql` as a migration role and grant the application read and insert access only.
- Set `OIDC_ISSUER`, `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET`, and `OIDC_REDIRECT_URI`. The redirect URL ends in `/auth/openid_connect/callback` and must match the identity provider’s registered HTTPS URL.
- Run `bin/rails db:migrate` as a release step. Provision the first workspace and member by their exact OIDC subject with `WORKSPACE="Staging" OIDC_SUBJECT="..." ROLE=admin bin/rails readout:grant`. Workspace roles apply to unrestricted projects. Use **Setup → Project access** to restrict a project and grant named members viewer or editor access. Use `bin/rails readout:revoke` with the workspace and OIDC subject to revoke membership and its project grants.
- Run `bin/rails readout:tick` every minute as a worker or scheduled job. Slack delivery is optional. Supply `READOUT_SLACK_DESTINATIONS` from the configuration Secret as a JSON object keyed by numeric project ID and then destination name. Each value is an HTTPS Slack incoming webhook. Project editors see names and may select only their project’s destinations. The legacy single-webhook variables remain supported for existing rules. Pending notifications retry a bounded number of times. Delivery is at least once within those limits and Slack may show a duplicate after an ambiguous response.
- Configure a separate, authenticated Collector pipeline for each project and environment. The repo’s Collector example is for loopback development. For staging use private ingress, TLS, a bounded persistent exporter queue where required, and ingress request size and rate limits. Keep browser-facing and OTLP ingress policies separate. Check the Collector’s own metrics for dropped records, queue saturation and export errors.
- Redact sensitive values before export. Readout drops sensitive attribute keys as an additional control. Log text is still application-provided content. Route templates and release identifiers should avoid customer data. Initial telemetry retention is 14 days.

## Install the application chart

Build and publish the Readout container to the approved registry. Provision the database schemas, configuration Secret, TLS ingress, and private telemetry Collector separately. The chart installs the Rails deployment, internal Service, migration Job, and alert CronJob.

```sh
helm upgrade --install readout charts/readout \
  --namespace observability \
  --set image=registry.example/readout:your-revision \
  --set host=readout.example \
  --set existingSecret=readout-config
```

The migration hook expects the configuration Secret to exist before installation. If migrations are run as a separate release step with separate credentials, disable the hook with `--set migration.enabled=false`.

## Verify the pilot

1. Send staging Rails web and worker telemetry, including a deployment event. Verify request totals against the existing dashboard and check that logs open the right trace and revision.
2. Replay `429` and `5xx` traffic on separate revisions. Check the rollout graphs and match alert preview to the live evaluator. Verify actual Slack delivery and recovery using an approved staging destination.
3. Test two workspaces and two credentials with identical service names. Verify authorization on live queries, traces, alert mutations, project setup, and notification destinations.
4. Force a Collector and query outage. Confirm that the Rails client keeps serving traffic, operators can see failed ingest or evaluation, and recovery is documented. Exercise an independent uptime check and restore tests before enabling production paging.
5. Benchmark peak telemetry, load on the monitored app, ClickHouse ingest and query latency. Establish project quotas and review ingress, retention, authorization, deletion, backups, and access logging with OPS before a production rollout.

## External uptime and runtime telemetry

Run the [HTTP probe Collector](../infra/collector-uptime.yml) from an independent network. Set `READOUT_UPTIME_URL` to an unauthenticated health URL, and set the private Readout endpoint and a credential scoped to the target project and environment. Run one Collector pipeline per destination and configure its URL as an operator setting. Readout displays HTTP 2xx checks, returned status codes, connection failures and gaps.

Use Collector infrastructure receivers and Rails exporters to send pod memory, CPU, restarts, process RSS and Ruby runtime metrics. For Sidekiq charts, send `sidekiq.queue.size` and `sidekiq.queue.latency` in seconds, along with `sidekiq.jobs.processed`, `sidekiq.jobs.failed`, and `sidekiq.jobs.retried` as per-minute values, and `sidekiq.job.duration.p95` in milliseconds. Use `messaging.destination.name` for the queue. Readout expects the per-minute job values and p95 to be pre-aggregated by the exporter. Monitor the independent probe and telemetry pipeline themselves as part of staging.

### Solid Queue and Linux capacity

Send both exporters through the project and environment's authenticated OpenTelemetry Collector.
Set `OTEL_EXPORTER_OTLP_METRICS_ENDPOINT` to the full HTTP metrics URL, including `/v1/metrics`, and set `OTEL_SERVICE_NAME` to the same name as the matching application telemetry. Set `READOUT_COLLECTOR_TOKEN` if that endpoint requires bearer authentication. Use HTTPS for remote export. Set `READOUT_SERVICE_VERSION` when the metrics represent a single deployed version. Leave it unset for a queue database shared by several versions.

- **Solid Queue.** Copy [the exporter](../examples/solid_queue_metrics.rb) into the monitored Rails application. Configure `READOUT_SOLID_QUEUES` with a comma-separated list of queue names and schedule `bin/rails runner path/to/solid_queue_metrics.rb` once a minute, once per monitored queue database. Schedule it outside Solid Queue so a stopped worker cannot stop measurement. It reads ready depth, time since the oldest job became ready, and unresolved terminal failures. Delayed jobs are excluded from ready depth. The exporter only reads the queue database and emits queue names and numeric values. For individual job traces, enable [OpenTelemetry Active Job instrumentation](https://github.com/open-telemetry/opentelemetry-ruby-contrib/tree/main/instrumentation/active_job) in the workers.
- **Fly.io.** Run `python3 script/instance_metrics.py machine` once a minute on each monitored Fly Machine. It reads machine CPU and memory from Linux and uses `FLY_MACHINE_ID` as the instance identifier.
- **Kamal.** Run `python3 script/instance_metrics.py container` from inside each monitored Linux container with a private cgroup v2 namespace. Ensure Python is included in the monitored image. CPU usage is relative to the visible CPU quota or affinity and uses a five-second sample by default. Memory is the cgroup's accounted usage and the limit configured on that cgroup. Set a container memory limit if you want a limit line. The exporter does not need the Docker socket. Set `READOUT_INSTANCE_ID` if the container hostname is not a suitable identifier.

Use a scheduler that reports failed exporter runs, and verify chart values against the queue and platform before relying on alerts.
