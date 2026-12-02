# Readout

Self-hosted, OpenTelemetry-native observability for Rails teams. Compare production releases, follow a spike to the requests and jobs affected, and preview an alert using the same evaluator that will run it.

[Try the demo](#try-the-demo) · [Connect an app](#connect-an-app) · [Deploy Readout](docs/STAGING.md) · [Contribute](CONTRIBUTING.md) · [Security](SECURITY.md) · [Changelog](CHANGELOG.md) · [Release scope](docs/BUILD.md)

## Try the demo

You’ll need Docker with Compose and Python 3. From a checkout of this repository, run:

```sh
docker compose up --build --wait
python3 script/sample_telemetry.py
```

Open [Readout on localhost](http://127.0.0.1:3000) and select **Open demo workspace**. The sample app has two releases. The canary throttles some publication requests and raises server errors on a subset of routes.

1. In **Overview**, select the canary release and compare it with the previous release. Click a `5xx` or `429` spike to narrow the log search to that time range.
2. Open a matching log and follow its trace to the deployment revision. **Errors** shows the related exception groups. **Uptime** shows the demo’s HTTP probe.
3. In **Logs**, select **Create alert** and run the historical preview. Try grouping by release and adjusting the threshold. In **Overview**, use the bell beside a chart to preview a metric alert.

Use **Refresh** if you open Readout while sample telemetry is still arriving. The demo exposes its app and OTLP ports on loopback. Run `docker compose down` when you’re done to stop it and retain the demo data.

## What you can do

| Workflow | Available today |
| --- | --- |
| Investigate a rollout | Compare request volume, HTTP `5xx`, `429`, and p95 latency across releases. Open matching traces from a spike and follow commit or CI links from deployment details. |
| Investigate a request | Search logs, group by supported fields, follow arrivals in Live Tail, and open trace waterfalls and grouped exceptions. |
| Monitor runtime and workers | See pod memory and limits, CPU, RSS, Ruby heap and GC, container restarts and OOMs, and Sidekiq queue and job metrics when exporters supply them. |
| Configure alerts | Preview log-count and absence rules, HTTP metric thresholds, gauge rules, and uptime rules. Select a project-scoped Slack destination when configured. |
| Give teams access | Create projects, scope and revoke ingestion credentials, and grant workspace or restricted-project access. |

See the [release tracker](docs/BUILD.md) for missing product features and deployment checks.

## Connect an app

1. In **Setup**, create a project and generate an ingestion credential for its environment. A GitHub repository URL enables commit links for Git SHA revisions.
2. Send logs, metrics, and traces to an OpenTelemetry Collector over OTLP. The supplied [Collector configuration](infra/collector.yml) accepts HTTP and gRPC. It exports OTLP/HTTP JSON to Readout with the project credential. Configure one trusted export pipeline per project and environment.
3. Set `service.name` and `service.version` in the emitting service. Put trace and span IDs in structured request logs to enable correlation. Use the [deployment event script](script/deployment_event.py) to publish rollout markers.
4. Send a test request, then select **Setup → Verify telemetry** to check which signals arrived and open an example correlated trace.

### Add Rails tracing

Add the following to the Rails application’s Gemfile and run `bundle install`.

```ruby
gem "opentelemetry-sdk"
gem "opentelemetry-exporter-otlp"
gem "opentelemetry-instrumentation-rails"
```

```ruby
# config/initializers/opentelemetry.rb
OpenTelemetry::SDK.configure do |config|
  config.use "OpenTelemetry::Instrumentation::Rails"
end
```

Set `OTEL_SERVICE_NAME`, add `service.version=<commit-sha>` to `OTEL_RESOURCE_ATTRIBUTES`, and set `OTEL_EXPORTER_OTLP_TRACES_ENDPOINT` to the Collector’s HTTP traces endpoint. The demo endpoint is `http://127.0.0.1:4318/v1/traces`. For Sidekiq tracing, install the Sidekiq instrumentation and enable it in the worker. Use your log forwarder and application or infrastructure exporters for the other signals. [OpenTelemetry Ruby guide](https://opentelemetry.io/docs/languages/ruby/getting-started/) · [Runtime and worker metrics](docs/STAGING.md#external-uptime-and-runtime-telemetry)

## Architecture and deployment

```mermaid
flowchart LR
  A["Rails services and HTTP probes"] --> C["OpenTelemetry Collector"]
  C --> R["Readout"]
  R --> H["ClickHouse telemetry"]
  R --> P["PostgreSQL configuration"]
```

Readout uses Rails for authorization, queries, and alert evaluation. React renders the investigation UI. The web app and scheduled alert worker use the same evaluator for previews, firing, and recovery.

Start with Compose for evaluation. For a shared installation, see the [Helm and staging guide](docs/STAGING.md) for external storage, OIDC, a private Collector, and notification configuration.

## Contributing and support

Open a [GitHub issue](https://github.com/andrebras/readout/issues) for a bug or feature proposal. Include the Readout revision and a minimal example using synthetic or redacted telemetry. Run `bin/ci` before opening a pull request: it runs the same checks as GitHub Actions. See [Contributing](CONTRIBUTING.md) for what it needs and how it runs, and the [changelog](CHANGELOG.md) for notable changes. Coding agents should read [AGENTS.md](AGENTS.md). Report security problems privately, as [SECURITY.md](SECURITY.md) explains, never in a public issue.

Readout is licensed under the [MIT License](LICENSE).
