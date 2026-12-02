# Readout staging

The repository includes a demonstration stack for local use. A staging installation uses the same Readout image with production Rails settings, its own PostgreSQL and ClickHouse databases, and a private Collector.

## Configure

- Set `RAILS_ENV=production`, `SECRET_KEY_BASE`, `READOUT_HOST`, `READOUT_PUBLIC_URL`, `DATABASE_URL`, `CLICKHOUSE_URL`, `CLICKHOUSE_DATABASE` if it differs from `readout`, `CLICKHOUSE_USER`, and `CLICKHOUSE_PASSWORD` through the deployment’s configuration and secret store. Set `READOUT_BEHIND_TLS_PROXY=1` when a trusted ingress terminates HTTPS. Keep the application and database network paths private. Use separate database migration, telemetry writer and telemetry reader roles where possible. Execute `infra/clickhouse.sql` as a migration role and grant the application read and insert access only.
- Set `OIDC_ISSUER`, `OIDC_CLIENT_ID`, `OIDC_CLIENT_SECRET`, and `OIDC_REDIRECT_URI`. The redirect URL ends in `/auth/openid_connect/callback` and must match the identity provider’s registered HTTPS URL.
- Run `bin/rails db:migrate` as a release step. Provision the first workspace and member by their exact OIDC subject with `WORKSPACE="Staging" OIDC_SUBJECT="..." ROLE=admin bin/rails readout:grant`. Workspace roles apply to unrestricted projects. Use **Setup → Project access** to restrict a project and grant named members viewer or editor access. Use `bin/rails readout:revoke` with the workspace and OIDC subject to revoke membership and its project grants.
- Run `bin/rails readout:tick` every minute as a worker or scheduled job. Slack delivery is optional. Configure `READOUT_SLACK_WEBHOOK` and the explicitly authorized numeric `READOUT_SLACK_PROJECT_ID` together for one project. Pending notifications retry a bounded number of times. Delivery is at least once within those limits and Slack may show a duplicate after an ambiguous response.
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

1. Send Revolution staging web and worker telemetry, including a deployment event. Verify request totals against the existing dashboard and check that logs open the right trace and revision.
2. Replay `429` and `5xx` traffic on separate revisions. Check the rollout graphs and match alert preview to the live evaluator. Verify actual Slack delivery and recovery using an approved staging destination.
3. Test two workspaces and two credentials with identical service names. Verify authorization on live queries, traces, alert mutations, project setup, and notification destinations.
4. Force a Collector and query outage. Confirm that the Rails client keeps serving traffic, operators can see failed ingest or evaluation, and recovery is documented. Exercise an independent uptime check and restore tests before enabling production paging.
5. Benchmark peak telemetry, load on the monitored app, ClickHouse ingest and query latency. Establish project quotas and review ingress, retention, authorization, deletion, backups, and access logging with OPS before a production rollout.

Native external probes, production capacity benchmarks, and delivery to multiple Slack destinations remain separate items in the build tracker.
