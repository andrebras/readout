class RuleEvaluation
  def self.normalize(input)
    raise ArgumentError, "Provide a rule definition" unless input.is_a?(Hash)

    case input["source"]
    when nil, "logs" then LogRule.normalize(input)
    when "metrics" then MetricRule.normalize(input)
    else raise ArgumentError, "Choose a supported rule source"
    end
  end

  def self.build(project, definition)
    evaluator = definition["source"] == "metrics" ? MetricRule : LogRule
    evaluator.new(project, definition)
  end

  def initialize(project, definition, store: Clickhouse.new)
    @project = project
    @definition = definition
    @store = store
  end

  def preview(at:)
    now = Time.current
    5.downto(0).map do |step|
      end_at = at - step * @definition.fetch("window").minutes
      evaluate(at: end_at, now: now).merge(end_at: end_at.iso8601)
    end
  end

  private

  def telemetry(at, now, received_by)
    input = @definition.fetch("filters").merge("from" => (at - @definition.fetch("window").minutes).iso8601, "to" => at.iso8601)
    TelemetryQuery.new(@project, input, now: now, store: @store, received_by: received_by)
  end

  def outcome(rows, volume)
    return { status: "too_many_groups", volume: volume, groups: [] } if rows.size > 100

    groups = rows.map do |row|
      value = row.fetch("value")
      threshold = @definition.fetch("threshold")
      firing = case @definition.fetch("operator")
      when "absent" then value.zero?
      when "below" then value < threshold
      else value > threshold
      end
      { group: row.fetch("group_name"), value: value, status: firing ? "firing" : "ok" }
    end
    status = groups.any? { |group| group.fetch(:status) == "firing" } ? "firing" : "ok"
    { status: status, volume: volume, groups: groups }
  end

  def no_data(volume)
    { status: "no_data", volume: volume, groups: [] }
  end
end
