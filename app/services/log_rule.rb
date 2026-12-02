class LogRule < RuleEvaluation
  GROUPS = %w[all service route version pod event].freeze
  WINDOWS = [ 1, 5, 10, 15, 30 ].freeze
  OPERATORS = %w[above absent].freeze

  def self.normalize(input)
    raise ArgumentError, "Provide a rule definition" unless input.is_a?(Hash)

    input = input.stringify_keys
    group = input.fetch("group", "all")
    operator = input.fetch("operator", "above")
    threshold = Integer(input.fetch("threshold", 0), exception: false)
    window = Integer(input.fetch("window", 5), exception: false)
    minimum_volume = Integer(input.fetch("minimum_volume", 0), exception: false)
    filters = input.fetch("filters", {})
    raise ArgumentError, "Invalid rule filters" unless filters.is_a?(Hash)

    filters = filters.stringify_keys.slice(*TelemetryQuery::ALLOWED_FILTERS)
    unless filters.values.all? { |value| value.is_a?(String) && value.size <= 220 } &&
        TelemetryQuery::STATUS.include?(filters.fetch("status", "all"))
      raise ArgumentError, "Invalid rule filters"
    end
    unless GROUPS.include?(group) && OPERATORS.include?(operator) && WINDOWS.include?(window) &&
        threshold&.between?(0, 1_000_000) && minimum_volume&.between?(0, 1_000_000)
      raise ArgumentError, "Invalid grouping, threshold, window, or minimum volume"
    end
    if operator == "absent" && (group != "all" || minimum_volume.zero?)
      raise ArgumentError, "Absence rules need an ungrouped search and minimum baseline log volume"
    end
    { "group" => group, "operator" => operator, "threshold" => threshold, "window" => window,
      "minimum_volume" => minimum_volume, "filters" => filters }
  end

  def evaluate(at:, now: Time.current, received_by: nil)
    query = telemetry(at, now, received_by)
    minimum = @definition.fetch("minimum_volume")
    volume = query.log_volume
    return no_data(volume) if volume.zero? || volume < minimum

    rows = query.alert_counts(@definition.fetch("group"))
    if rows.empty? && @definition.fetch("group") == "all"
      rows = [ { "group_name" => "All matching logs", "value" => 0 } ]
    end
    outcome(rows.map { |row| row.merge("value" => row.fetch("value").to_i) }, volume)
  end
end
