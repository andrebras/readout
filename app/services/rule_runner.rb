class RuleRunner
  def initialize(at: Time.current.change(sec: 0))
    @at = at
  end

  def run
    AlertRule.where(enabled: true).includes(:project).find_each do |rule|
      evaluate(rule)
    rescue Clickhouse::Unavailable, ArgumentError => error
      Rails.logger.warn("Alert evaluation failed for rule #{rule.id} (#{error.class})")
    end
  end

  private

  def evaluate(rule)
    rule.with_lock do
      next unless rule.enabled
      next if rule.evaluated_at && rule.evaluated_at >= @at

      evaluated_at = Time.current
      result = RuleEvaluation.build(rule.project, rule.definition).evaluate(at: @at, now: evaluated_at, received_by: evaluated_at)
      if %w[ok firing].include?(result.fetch(:status))
        groups = result.fetch(:groups).index_by { |group| group.fetch(:group) }
        active = rule.alert_states.where(status: "firing").pluck(:group_name).to_set
        unless rule.definition["source"] == "metrics"
          active.each do |name|
            groups[name] ||= { group: name, status: "ok", value: 0 }
          end
        end
        changed = groups.keys.select { |name| active.include?(name) != (groups.fetch(name).fetch(:status) == "firing") }
        evidence = AlertEvidence.new(rule, at: @at, received_by: evaluated_at, volume: result.fetch(:volume)).capture(changed)
        groups.each_value { |group| write_state(rule, group, evidence[group.fetch(:group)]) }
      end
      status = result.fetch(:status)
      status = "firing" if status == "ok" && rule.alert_states.exists?(status: "firing")
      rule.update!(status: status, evaluated_at: @at)
    end
  end

  def write_state(rule, result, evidence)
    state = rule.alert_states.find_by(group_name: result.fetch(:group))
    next_status = result.fetch(:status)
    value = result.fetch(:value)
    return if next_status == "ok" && state.nil?

    state ||= rule.alert_states.build(group_name: result.fetch(:group))
    old_status = state.status || "ok"

    state.update!(status: next_status, value: value)
    if old_status != next_status
      rule.alert_transitions.create!(group_name: state.group_name, status: next_status, value: value, evidence: evidence)
    end
    state.destroy! if next_status == "ok"
  end
end
