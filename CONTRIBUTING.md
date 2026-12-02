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

`bin/ci` runs every check in one command, the same ones as CI (continuous integration, the [GitHub Actions workflow](.github/workflows/ci.yml) that runs on every pull request). Run it, and make sure it passes, before you open a pull request. The workflow file stays the source of truth if the two ever differ.

It has two groups. `bin/ci quality` runs the fast checks: Ruby, frontend and Python style, TypeScript types, the Zeitwerk autoloading check, security audits, and the Helm chart. `bin/ci integration` starts the Compose stack and runs the Rails tests with their coverage minimum and the Chromium workflow against the demo.

You need:

- The Ruby version in [`.ruby-version`](.ruby-version), with `bundle install` done.
- Node 24.
- [Helm](https://helm.sh/docs/intro/install/).
- Docker with Compose.
- Python 3. `bin/ci quality` installs Ruff, the pinned Python linter and formatter from [`requirements-dev.txt`](requirements-dev.txt), into a local `.venv` folder.
- For `bin/ci integration`, Playwright in Python 3: `python3 -m pip install playwright==1.56.0 && python3 -m playwright install chromium`. Set `PYTHON` if Playwright lives in another Python, such as a virtual environment.

The integration checks run as a separate Compose project on ports 13000, 14317 and 14318, so you can keep the demo running. They print service logs on failure, always stop their stack, and leave the Ruby coverage report in `coverage/`.

To run one check on its own, use its command, for example `bin/rubocop`, `bin/brakeman`, `npm run lint` or `npm run typecheck`.

Two tools fix formatting for you. Prettier formats the frontend and the configuration files: run `npm run format`. Ruff formats the Python scripts in `script/`: run `.venv/bin/ruff format script` after `bin/ci quality` has installed it. CI fails when a file is not formatted.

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
