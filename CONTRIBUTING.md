# Contributing to Readout

Start by reproducing the behavior with the [local demo](README.md#try-the-demo). For telemetry issues, include a synthetic or redacted OpenTelemetry example and identify the signal, service, and expected result. Open a [GitHub issue](https://github.com/andrebras/readout/issues) to report bugs or discuss substantial changes.

## Check your change

The [GitHub Actions workflow](.github/workflows/ci.yml) is the source of truth for CI. For frontend changes, use Node 24 and run:

```sh
npm ci
npm run lint
npm run build
```

For Ruby changes, use the Ruby version in [`.ruby-version`](.ruby-version).

```sh
bundle install
bundle exec rubocop
bundle exec brakeman --no-pager
bundle exec bundler-audit check --update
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

## Open a pull request

Describe the behavior change and how you verified it. Update the relevant setup or operations instructions if the change affects configuration. Use synthetic data for screenshots and fixtures, including logs, traces, and webhook examples. A change to query scope or authorization should cover the relevant workspace and project boundary.
