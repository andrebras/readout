# Readout

OpenTelemetry observability for Rails teams. Compare releases, follow logs into traces and grouped exceptions, watch pod and Sidekiq health, and preview log, metric and uptime alerts.

## Run locally

Requires Docker Compose and Python 3.

```sh
docker compose up --build --wait
python3 script/sample_telemetry.py
```

Open [Readout on localhost](http://127.0.0.1:3000) and choose **Open demo workspace**. The sample contains a canary that throttles requests and raises server errors on a subset of routes. Open **Logs**, select **429**, open a matching log and its trace, then use **Create alert** to preview a rule. The demo also runs a local HTTP probe. The demo endpoints bind to loopback.

## Connect a service

1. An administrator adds a project in **Setup**. Add its GitHub repository to get links from revisions to commits.
2. An editor creates an ingestion credential for that project and environment. The token is shown once and can be revoked in **Setup**.
3. Point instrumented services at an OpenTelemetry Collector using OTLP. The included Collector config receives HTTP and gRPC and exports OTLP/HTTP JSON to Readout with the project credential. Use one trusted Collector pipeline per destination project and environment.
4. In **Setup → Verify telemetry**, choose the environment and make a test request to see incoming logs, metrics, and traces. Open the example correlated trace when it is available.
5. Send standard resource attributes such as `service.name` and `service.version`. For deploy markers, use [the deployment event example](script/deployment_event.py). Readout assigns the environment from the ingestion credential.

Readout connects log and trace records through OpenTelemetry trace IDs. It supports metric gauges, sums, and explicit histograms. The request overview uses delta `http.server.request.duration` histograms with HTTP status and normalized route attributes where available. It labels an observed-span fallback because sampling affects the counts. Live Tail polls for recently ingested events and shows the latest 150 matches. The historical log chart and top groups run server-side over the selected time range.

Workspace members can have viewer, editor, or administrator access. An administrator can restrict a project and grant access to specific workspace members in **Setup**.

## Rails tracing quick start

For a Rails service without tracing, add the OpenTelemetry SDK, OTLP exporter, and Rails instrumentation to the Gemfile.

```ruby
gem "opentelemetry-sdk"
gem "opentelemetry-exporter-otlp"
gem "opentelemetry-instrumentation-rails"
# Add opentelemetry-instrumentation-sidekiq for worker processes.
```

Configure the SDK in an initializer and enable the integrations installed by the app.

```ruby
# config/initializers/opentelemetry.rb
OpenTelemetry::SDK.configure do |config|
  config.use "OpenTelemetry::Instrumentation::Rails"
end
```

Set `OTEL_SERVICE_NAME` and `OTEL_EXPORTER_OTLP_TRACES_ENDPOINT` to the Collector’s HTTP traces endpoint, for example `http://127.0.0.1:4318/v1/traces` in the local demo. Set `OTEL_RESOURCE_ATTRIBUTES=service.version=<commit-sha>` or add that value to the app’s existing resource attributes. Enable the Sidekiq integration in worker processes when installed.

For logs, forward structured records with the same service and version plus the current trace and span IDs. For pod memory and worker metrics, configure the Collector to scrape the corresponding application and infrastructure exporters. See [the OpenTelemetry Ruby guide](https://opentelemetry.io/docs/languages/ruby/getting-started/) and the [Collector chart documentation](https://opentelemetry.io/docs/platforms/kubernetes/helm/collector/).

## Development and rollout

- [Build status and release gates](docs/BUILD.md)
- [Staging configuration and verification](docs/STAGING.md)
- [License](LICENSE)
