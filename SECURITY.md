# Security policy

## Supported versions

Readout has no releases yet. Only the latest commit on `main` gets security fixes. If you run an older copy, update first and check whether the problem is still there.

## Report a vulnerability

Please report security problems privately. Do not open a public issue, pull request or discussion about them, because that shows the problem to everyone before a fix exists.

1. Go to the [Security tab](https://github.com/andrebras/readout/security) of this repository.
2. Click **Report a vulnerability**. This opens a private report that only the maintainers can see.
3. Describe the problem, the steps to reproduce it, what an attacker could do with it, and the Readout commit you used. Use synthetic or redacted telemetry in examples, never real logs, credentials or webhook URLs.

Please do not talk about the problem in public until a fix is on `main`.

## What is in scope

Readout stores telemetry for several projects and workspaces, and decides who can see and change each one. Reports are welcome on anything that breaks those boundaries, for example:

- **Ingestion credentials.** Readout accepts logs, metrics and traces over OTLP (the OpenTelemetry Protocol) at `/v1/logs`, `/v1/metrics` and `/v1/traces`. Each request must carry a project credential. A problem here is sending telemetry without a valid credential, with a revoked one, or into a project or environment the credential is not scoped to; recovering a credential from what Readout stores; or getting past the request size limit.
- **Project access restrictions.** Workspace roles apply to unrestricted projects. A restricted project is visible only to workspace admins and to members with a grant on that project. A problem here is reading or changing a project's telemetry, alert rules, credentials or access list without the right role.
- **Sign-in.** Shared installations sign people in with OIDC (OpenID Connect) through an identity provider. A problem here is signing in as someone else, keeping a session after sign-out, or reaching the local demo sign-in outside development.
- **Slack destinations.** Alert notifications go to Slack webhooks configured per project by the operator. A problem here is seeing a webhook URL in the browser, selecting another project's destination, or making Readout send requests to a host other than Slack.
- **Telemetry data isolation.** All projects share one ClickHouse database. A problem here is a query, trace link, log search, alert preview or diagnostic that returns another project's or workspace's data.

Also in scope: cross-site scripting through telemetry content (log text, attribute values, service or route names), cross-site request forgery on the web app, and unsafe defaults in the Helm chart in `charts/readout`.

Out of scope:

- The local demo started with `docker compose up`. It uses fixed development passwords and a demo sign-in, and publishes its ports on loopback only. Do not expose it to a network.
- Problems in a dependency that Readout uses as documented, such as Rails, ClickHouse, PostgreSQL or the OpenTelemetry Collector. Please report those to that project. Do tell us if Readout uses a dependency in an unsafe way.
- Sensitive data that an application sends in its own telemetry. Readout drops some sensitive attribute keys as an extra control, but redacting data before export is the sender's job, as the [staging guide](docs/STAGING.md#configure) explains.
