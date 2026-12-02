# Changelog

Notable changes to Readout are listed here, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Readout has no releases or version numbers yet, so every change is listed under "Unreleased". See [CONTRIBUTING.md](CONTRIBUTING.md#update-the-changelog) for when to add a line.

## Unreleased

### Added

- Alert history records firing and recovery windows, evaluation inputs and evidence samples. Slack includes a link to the original event.

- Release findings highlight routes with more errors, slower requests, or more throttling, and link newly observed and returning error groups to traces.

- The first working application: OTLP (OpenTelemetry Protocol) ingestion of logs, metrics and traces; release comparison, log search, Live Tail, trace waterfalls and grouped exceptions; runtime, worker and uptime views; alert rules with historical preview and project-scoped Slack delivery; workspaces, restricted projects and ingestion credentials; and a Docker Compose demo and a Helm chart. ([#1](https://github.com/andrebras/readout/pull/1))
- An open-source README and a release tracker in `docs/BUILD.md`. ([#2](https://github.com/andrebras/readout/pull/2))
