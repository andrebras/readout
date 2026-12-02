# Readout

OpenTelemetry observability for Rails teams. Investigate request health, compare releases, follow structured logs, open the matching trace, and turn a log search into an alert.

## Run locally

Requires Docker Compose and Python 3.

```sh
docker compose up --build --wait
python3 script/sample_telemetry.py
```

Open [Readout on localhost](http://127.0.0.1:3000) and choose **Open demo workspace**. The sample contains a canary that throttles requests and raises server errors on a subset of routes. Open **Logs**, select **429**, open a matching log and its trace, then use **Create alert** to preview a rule. The demo endpoints bind to loopback.

## Connect a service

1. An administrator adds a project in **Setup**. Add its GitHub repository to get links from revisions to commits.
2. An editor creates an ingestion credential for that project and environment. The token is shown once and can be revoked in **Setup**.
3. Point instrumented services at an OpenTelemetry Collector using OTLP. The included Collector config receives HTTP and gRPC and exports OTLP/HTTP JSON to Readout with the project credential. Use one trusted Collector pipeline per destination project and environment.
4. Send standard resource attributes such as `service.name` and `service.version`. For deploy markers, use [the deployment event example](script/deployment_event.py). Readout assigns the environment from the ingestion credential.

Readout connects log and trace records through OpenTelemetry trace IDs. It supports metric gauges, sums, and explicit histograms. The request overview uses delta `http.server.request.duration` histograms with HTTP status and normalized route attributes where available. It labels an observed-span fallback because sampling affects the counts. Live Tail polls for recently ingested events and shows the latest 150 matches. The historical log chart and top groups run server-side over the selected time range.

## Development and rollout

- [Build status and release gates](docs/BUILD.md)
- [Staging configuration and verification](docs/STAGING.md)
- [License](LICENSE)
