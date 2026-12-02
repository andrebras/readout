# Run using bin/ci. With no argument it runs every group; pass "quality" or
# "integration" to run only that group.
GROUPS = %w[quality integration].freeze
SELECTED = ARGV.empty? ? GROUPS : ARGV
abort "Usage: bin/ci [#{GROUPS.join("|")}]" unless (SELECTED - GROUPS).empty?

CI.run do
  # A missing tool fails the run with an install hint instead of a bare "command not found".
  def tool?(name, hint)
    return true if system("command -v #{name} >/dev/null 2>&1")

    failure "#{name} is missing", hint
    results << false
    false
  end

  if SELECTED.include?("quality")
    step "Style: Ruby", "bin/rubocop"
    step "Security: Rails static analysis", "bin/brakeman --quiet --no-pager"
    step "Security: Gem audit", "bin/bundler-audit check --update"
    step "Autoloading: Zeitwerk", "bin/rails zeitwerk:check"

    if tool?("npm", "Install Node 24, for example with 'brew install node@24'")
      step "Setup: Frontend packages", "npm ci --no-audit --no-fund"
      step "Style: Frontend lint", "npm run lint"
      step "Style: Prettier", "npm run format:check"
      step "Types: TypeScript", "npm run typecheck"
      step "Security: npm audit (production, high)", "npm audit --omit=dev --audit-level=high"
    end

    if tool?("python3", "Install Python 3, for example with 'brew install python'")
      # Installs the pinned tools from requirements-dev.txt into .venv; pip skips them when already there.
      step "Setup: Python tools", "python3 -m venv .venv && .venv/bin/pip install --quiet --disable-pip-version-check -r requirements-dev.txt"
      step "Style: Python lint (Ruff)", ".venv/bin/ruff check script"
      step "Style: Python format (Ruff)", ".venv/bin/ruff format --check script"
    end

    if tool?("helm", "Install Helm, for example with 'brew install helm'")
      step "Kubernetes: Helm lint", "helm lint charts/readout -f charts/readout/ci/test-values.yaml"
      step "Kubernetes: Helm template", "helm template readout charts/readout -f charts/readout/ci/test-values.yaml >/dev/null"
    end
  end

  if SELECTED.include?("integration")
    step "Integration: Compose stack, Rails tests and browser smoke", "bin/integration"
  end
end
