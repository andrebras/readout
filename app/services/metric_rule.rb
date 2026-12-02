class MetricRule < RuleEvaluation
  METRICS = %w[error_rate throttle_rate p95 gauge uptime].freeze
  GROUPS = %w[all service version pod].freeze
  FILTERS = %w[environment service version route pod].freeze

  def self.normalize(input)
    metric = input["metric"]
    group = input.fetch("group", "all")
    operator = input.fetch("operator", "above")
    threshold = Float(input["threshold"], exception: false)
    window = Integer(input.fetch("window", 5), exception: false)
    minimum = Integer(input.fetch("minimum_volume", 1), exception: false)
    filters = input["filters"]
    name = input["metric_name"].to_s
    unit = input["metric_unit"].to_s
    valid = METRICS.include?(metric) && GROUPS.include?(group) && %w[above below].include?(operator) &&
      threshold&.between?(-1e12, 1e12) && LogRule::WINDOWS.include?(window) && minimum&.between?(1, 1_000_000) &&
      filters.is_a?(Hash) && filters.slice(*FILTERS).values.all? { |value| value.is_a?(String) && value.size <= 220 }
    raise ArgumentError, "Choose a metric, threshold, window and valid filters" unless valid
    if metric == "gauge" && (!name.match?(/\A[a-zA-Z][a-zA-Z0-9_.\/-]{0,179}\z/) || unit.size > 24)
      raise ArgumentError, "Enter a metric name and its OTLP unit"
    end
    if %w[error_rate throttle_rate uptime].include?(metric) && !threshold.between?(0, 100)
      raise ArgumentError, "Set a percentage threshold between 0 and 100"
    end
    { "source" => "metrics", "metric" => metric, "group" => metric == "uptime" ? "all" : group,
      "operator" => operator, "threshold" => threshold, "window" => window, "minimum_volume" => minimum,
      "metric_name" => name, "metric_unit" => unit, "filters" => filters.slice(*FILTERS) }
  end

  def evaluate(at:, now: Time.current, received_by: nil)
    rows = telemetry(at, now, received_by).metric_values(@definition)
    volume = rows.sum { |row| row.fetch("samples") }
    eligible = rows.select { |row| row["value"] && row.fetch("samples") >= @definition.fetch("minimum_volume") }
    return no_data(volume) if eligible.empty?

    outcome(eligible, volume)
  end
end
