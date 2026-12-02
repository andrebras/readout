class AlertEvidenceQuery < TelemetryQuery
  def sample_ids(definition, groups)
    return {} if groups.empty?

    if definition["source"] != "metrics"
      return select_ids(filters, "logs", LOG_GROUPS.fetch(definition.fetch("group")), groups)
    end

    metric = definition.fetch("metric")
    scope = filters.slice(*MetricRule::FILTERS)
    group = METRIC_GROUPS.fetch(definition.fetch("group"))
    case metric
    when "uptime"
      select_ids(scope.slice("environment"), "metrics", ENDPOINT, groups, UPTIME)
    when "gauge"
      select_ids(scope, "metrics", group, groups, GAUGE, metric_name: definition.fetch("metric_name"), unit: definition.fetch("metric_unit"))
    else
      input = select_ids(scope, "metrics", group, groups, HTTP_HISTOGRAM)
      trace_scope = scope.merge("status" => { "error_rate" => "5xx", "throttle_rate" => "429" }.fetch(metric, "all"))
      traces = select_ids(trace_scope, "traces", group, groups, "JSONExtractString(attributes, 'readout.span_kind') = '2'")
      input.merge(traces) { |_name, metrics, related| metrics + related }
    end
  end

  def records(ids, window)
    return [] if ids.empty?

    clause, values = where({}, signal: nil, use_time: false)
    @store.select(<<~SQL, values.merge(ids: ids.to_json, start_at: window.fetch("from"), end_at: window.fetch("to")))
      SELECT toString(event_id) AS event_ref, occurred_at, signal, service, environment, version, route,
        status, severity, name, body, trace_id, value, metric_count, duration_ms
      FROM telemetry WHERE #{clause}
        AND occurred_at >= parseDateTime64BestEffort({start_at:String})
        AND occurred_at < parseDateTime64BestEffort({end_at:String})
        AND has(JSONExtract({ids:String}, 'Array(String)'), toString(event_id))
      ORDER BY occurred_at DESC, event_id DESC LIMIT 10
    SQL
  end

  private

  def select_ids(scope, signal, group, groups, condition = "1", **bindings)
    clause, values = where(scope, signal: signal)
    @store.select(<<~SQL, values.merge(bindings, groups: groups.to_json))
      SELECT #{group} AS evidence_group, toString(event_id) AS event_ref
      FROM telemetry WHERE #{clause} AND (#{condition})
        AND has(JSONExtract({groups:String}, 'Array(String)'), #{group})
      ORDER BY occurred_at DESC, event_id DESC LIMIT 5 BY evidence_group
    SQL
      .group_by { |row| row.fetch("evidence_group") }
      .transform_values { |rows| rows.pluck("event_ref") }
  end
end
