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

      result = RuleEvaluation.build(rule.project, rule.definition).evaluate(at: @at)
      if %w[ok firing].include?(result.fetch(:status))
        groups = result.fetch(:groups).index_by { |group| group.fetch(:group) }
        unless rule.definition["source"] == "metrics"
          rule.alert_states.where(status: "firing").pluck(:group_name).each do |name|
            groups[name] ||= { group: name, status: "ok", value: 0 }
          end
        end
        groups.each_value { |group| write_state(rule, group) }
      end
      status = result.fetch(:status)
      status = "firing" if status == "ok" && rule.alert_states.exists?(status: "firing")
      rule.update!(status: status, evaluated_at: @at)
    end
  end

  def write_state(rule, result)
    state = rule.alert_states.find_or_initialize_by(group_name: result.fetch(:group))
    next_status = result.fetch(:status)
    value = result.fetch(:value)
    old_status = state.status || "ok"
    return if next_status == "ok" && state.new_record?

    state.update!(status: next_status, value: value)
    if old_status != next_status
      rule.alert_transitions.create!(group_name: state.group_name, status: next_status, value: value)
    end
    state.destroy! if next_status == "ok"
  end
end
