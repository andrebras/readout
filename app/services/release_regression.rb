class ReleaseRegression
  MIN_REQUESTS = 20

  def initialize(query, baseline)
    @query = query
    @candidate = query.filters.fetch("version")
    @baseline = baseline
    unless @candidate.present? && baseline.is_a?(String) && baseline.present? && baseline.size <= 120 && @candidate != baseline
      raise ArgumentError, "Choose two different releases"
    end
    raise ArgumentError, "Choose an environment to compare releases" if query.filters["environment"].blank?
  end

  def report
    routes = @query.release_routes(@candidate, @baseline)
    pairs = routes.group_by { |row| row.values_at(:service, :route) }
    comparable = pairs.values.filter_map { |rows| compare(rows) }
    services = comparable.pluck(:service).uniq
    errors = @query.release_errors(@candidate, @baseline) if services.any?
    {
      comparable_routes: comparable.size, skipped_routes: pairs.size - comparable.size, minimum_requests: MIN_REQUESTS,
      history_days: 7,
      routes: comparable.select { |route| route[:findings].any? }.sort_by { |route| rank(route) }.first(20),
      errors: Array(errors).select { |error| services.include?(error.fetch("service")) }.first(20)
    }
  end

  private

  def compare(rows)
    candidate = rows.find { |row| row[:version] == @candidate }
    baseline = rows.find { |row| row[:version] == @baseline }
    return unless [ candidate, baseline ].all? { |row| row && row.fetch(:requests) >= MIN_REQUESTS }

    newer = rates(candidate)
    older = rates(baseline)
    extra_errors = newer[:errors] - newer[:requests] * older[:error_rate] / 100
    findings = []
    findings << "errors" if newer[:error_rate] - older[:error_rate] >= 1 && extra_errors >= 2
    if newer[:p95] && older[:p95] && newer[:p95] >= older[:p95] * 1.25 && newer[:p95] - older[:p95] >= 50
      findings << "latency"
    end
    findings << "throttling" if newer[:throttle_rate] - older[:throttle_rate] >= 1 && newer[:throttled] >= 2

    { service: candidate[:service], route: candidate[:route], candidate: newer, baseline: older,
      findings: findings, extra_errors: extra_errors.round(2) }
  end

  def rates(row)
    row.slice(:requests, :errors, :throttled, :p95).merge(
      error_rate: 100.0 * row[:errors] / row[:requests], throttle_rate: 100.0 * row[:throttled] / row[:requests])
  end

  def rank(route)
    findings = route.fetch(:findings)
    [ findings.include?("errors") ? 0 : findings.include?("latency") ? 1 : 2,
      -route.fetch(:extra_errors), -route.fetch(:candidate).fetch(:requests), route.fetch(:service), route.fetch(:route) ]
  end
end
