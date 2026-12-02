# Contributing to Readout

Thank you for helping. This guide explains how to run Readout on your computer, which checks a change must pass, and how to send it.

To report a security problem, do not open an issue: follow [SECURITY.md](SECURITY.md).

Start by reproducing the behavior with the [local demo](README.md#try-the-demo). For telemetry issues, include a synthetic or redacted OpenTelemetry example and identify the signal, service, and expected result. Open a [GitHub issue](https://github.com/andrebras/readout/issues) to report bugs or discuss substantial changes. For anything bigger than a small fix, open an issue before you write code, so we can agree on the approach.

## Run Readout locally

You need Docker with Compose and Python 3. The demo stack runs Readout, PostgreSQL (which holds workspaces, projects and alert rules), ClickHouse (which holds telemetry) and an OpenTelemetry Collector:

```sh
docker compose up --build --wait
python3 script/sample_telemetry.py
```

Open [Readout on localhost](http://127.0.0.1:3000) and select **Open demo workspace**. Run `docker compose down` to stop it. The [README](README.md#try-the-demo) walks through the demo.

## Check your change

`bin/ci` runs every check below in one command, the same ones as CI (continuous integration, the [GitHub Actions workflow](.github/workflows/ci.yml) that runs on every pull request). Run it, and make sure it passes, before you open a pull request. The workflow file stays the source of truth if the two ever differ.

To run one check on its own: for frontend changes, use Node 24 and run:

```sh
npm ci
npm run lint
npm run typecheck
npm run build
```

For Ruby changes, use the Ruby version in [`.ruby-version`](.ruby-version).

```sh
bundle install
bundle exec rubocop
bundle exec brakeman --no-pager
bundle exec bundler-audit check --update
```

For changes to the Helm chart in `charts/readout`, run:

```sh
helm lint charts/readout -f charts/readout/ci/test-values.yaml
helm template readout charts/readout -f charts/readout/ci/test-values.yaml >/dev/null
```

Run the integration suite against a fresh local demo stack with a dedicated test database in PostgreSQL and ClickHouse:

```sh
docker compose up --build --wait
sed 's/IF NOT EXISTS readout/IF NOT EXISTS readout_test/g' infra/clickhouse.sql |
  docker compose exec -T clickhouse clickhouse-client --user readout --password local-readout --multiquery

docker compose exec -T \
  -e RAILS_ENV=test \
  -e DATABASE_URL=postgresql://readout:local-readout@postgres/readout_test \
  readout bin/rails db:prepare

docker compose exec -T \
  -e RAILS_ENV=test \
  -e DATABASE_URL=postgresql://readout:local-readout@postgres/readout_test \
  -e READOUT_CLICKHOUSE_TEST=1 \
  readout bundle exec ruby test/readout_test.rb
```

The Ruby tests report line and branch coverage. CI also runs the Chromium workflow, which exercises the demo through its normal UI.

## Send a change

1. Create a branch from `main`. Every change goes through a pull request; nobody pushes to `main` directly.
2. Make your change, with tests where they apply. A change to query scope or authorization should cover the relevant workspace and project boundary.
3. Run `bin/ci` and fix anything it reports.
4. Update the [README](README.md) or the guides in [`docs/`](docs) when you change setup, configuration or what a person can do.
5. Push your branch and open a pull request. Fill in the template: a summary, why, what changed, how you tested it, and notes for the reviewer.

Use synthetic data for screenshots and fixtures, including logs, traces, and webhook examples.

### Keep pull requests small

Each pull request should do one thing and be easy to review in one sitting. Aim for about 100 changed lines of real code, and never more than 400. Tests, docs and generated files don't count toward that limit. Split a larger change into several pull requests that each work on their own, and link the others from each pull request's description.

### Commits

Make each commit one change that a reviewer can understand on its own. Write the subject as a short sentence in the imperative mood, starting with a capital letter and with no full stop, as in the existing history: `Add restricted projects to the access list`. Add a body only when the reason is not obvious from the subject.

### Update the changelog

[CHANGELOG.md](CHANGELOG.md) lists changes that people running or using Readout will notice. A pull request does not need a changelog line by default. Add one under "Unreleased" only when your pull request completes such a change. In a series of stacked pull requests, only the last one adds the line, so the others don't conflict with each other. Internal changes, such as refactoring, tests, CI and contributor docs, get no line.
