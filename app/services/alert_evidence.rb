class AlertEvidence
  def initialize(rule, at:, received_by:, volume:)
    @rule = rule
    @definition = rule.definition
    @received_by = received_by
    @volume = volume
    @window = { "from" => (at - @definition.fetch("window").minutes).iso8601, "to" => at.iso8601 }
  end

  def capture(groups)
    return {} if groups.empty?

    input = @definition.fetch("filters").merge(@window)
    query = AlertEvidenceQuery.new(@rule.project, input, now: @received_by, received_by: @received_by)
    build(groups, query.sample_ids(@definition, groups), true)
  rescue Clickhouse::Unavailable
    build(groups, {}, false)
  end

  private

  def build(groups, references, captured)
    snapshot = {
      "rule_name" => @rule.name, "definition" => @definition.except("destination"), "window" => @window,
      "received_by" => @received_by.iso8601(3), "volume" => @volume, "captured" => captured,
      "destination" => @definition.fetch("destination", "on-call")
    }
    groups.index_with { |group| snapshot.merge("sample_ids" => references.fetch(group, [])) }
  end
end
