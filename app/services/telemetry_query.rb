class TelemetryQuery
  STATUS = %w[all 429 4xx 5xx].freeze
  MAX_RANGE = 24.hours
  ALLOWED_FILTERS = %w[environment service version route pod severity event text status].freeze

  attr_reader :start_at, :end_at, :filters

  def initialize(project, input, now: Time.current, store: Clickhouse.new)
    @project = project
    @store = store
    @filters = ALLOWED_FILTERS.index_with { |key| string(input[key], 220) }
    @filters["status"] = "all" if filters["status"].empty?
    raise ArgumentError, "Choose a supported status filter" unless STATUS.include?(filters["status"])

    @end_at = input["to"].present? ? parse_time(input["to"]) : now
    @start_at = input["from"].present? ? parse_time(input["from"]) : @end_at - 1.hour
    raise ArgumentError, "Choose a valid time window up to 24 hours" unless start_at < end_at && end_at - start_at <= MAX_RANGE && end_at <= now + 5.minutes && start_at >= now - 14.days
  end

  def overview(compare)
    query_filters = filters.except("severity", "event", "text", "status", "version").merge("version" => "")
    revisions, revision_bindings = revision_filter(compare)
    metric_clause, metric_values = where(query_filters, signal: "metrics")
    histograms = @store.select(<<~SQL, metric_values.merge(revision_bindings))
      SELECT toUnixTimestamp(toStartOfMinute(occurred_at)) AS bucket, version, status, metric_bounds,
        sum(metric_count) AS requests, sumForEach(metric_buckets) AS buckets
      FROM telemetry WHERE #{metric_clause}#{revisions}
        AND name = 'http.server.request.duration' AND status >= 100
        AND JSONExtractString(attributes, 'readout.temporality') = '1'
        AND JSONExtractString(attributes, 'unit') = 's'
      GROUP BY bucket, version, status, metric_bounds ORDER BY bucket ASC LIMIT 12001
    SQL
    raise ArgumentError, "Choose a narrower time range or a specific service" if histograms.size > 12_000

    rows = histograms.empty? ? span_series(query_filters, revisions, revision_bindings) : histogram_series(histograms)
    {
      series: rows, deployments: deployments, releases: releases, services: services,
      memory: memory, jobs: jobs, from: start_at.iso8601, to: end_at.iso8601,
      source: histograms.empty? ? "Observed HTTP spans · counts may reflect sampling" : "HTTP request metrics · estimated p95"
    }
  end

  def logs(live: false)
    clause, values = where(filters, signal: "logs", live: live)
    order = live ? "received_at" : "occurred_at"
    @store.select(<<~SQL, values)
      SELECT occurred_at, received_at, event_id, service, version, route, pod, status, severity,
        name, body, trace_id, span_id, attributes FROM telemetry WHERE #{clause}
      ORDER BY #{order} DESC, event_id DESC LIMIT 150
    SQL
  end

  def connection
    scope = filters.slice("environment")
    clause, values = where(scope, signal: nil, live: true)
    counts = @store.select(<<~SQL, values)
      SELECT signal, count() AS records, max(received_at) AS latest
      FROM telemetry WHERE #{clause} GROUP BY signal
    SQL
    logs, bindings = where(scope, signal: "logs", live: true)
    candidates = @store.select(<<~SQL, bindings)
      SELECT trace_id, service FROM telemetry
      WHERE #{logs} AND trace_id != '' ORDER BY received_at DESC LIMIT 50
    SQL
    if candidates.any?
      traces, trace_bindings = where(scope, signal: "traces", live: true)
      found = @store.select(<<~SQL, trace_bindings.merge(ids: candidates.pluck("trace_id").uniq.join(","))).first
        SELECT trace_id FROM telemetry
        WHERE #{traces} AND has(splitByChar(',', {ids:String}), trace_id) LIMIT 1
      SQL
    end
    example = candidates.find { |item| item["trace_id"] == found&.fetch("trace_id") }
    { signals: counts, trace_id: example&.fetch("trace_id"), example_service: example&.fetch("service") }
  end

  def log_insights(group)
    clause, values = where(filters, signal: "logs")
    volume = @store.select(<<~SQL, values)
      SELECT toUnixTimestamp(toStartOfMinute(occurred_at)) AS bucket, count() AS value
      FROM telemetry WHERE #{clause} GROUP BY bucket ORDER BY bucket ASC LIMIT 1500
    SQL
    groups = group.present? && LogRule::GROUPS.include?(group) ? alert_counts(group).first(12) : []
    { volume: volume, groups: groups }
  end

  def trace(id)
    raise ArgumentError, "Invalid trace ID" unless id.match?(/\A[0-9a-f]{32}\z/i)

    clause, values = where(filters.slice("environment"), signal: "traces", use_time: false)
    id = id.downcase
    @store.select(<<~SQL, values.merge(trace_id: id))
      SELECT occurred_at, service, version, route, pod, status, severity, name, body, trace_id,
        span_id, parent_span_id, duration_ms, attributes FROM telemetry
      WHERE #{clause} AND trace_id = {trace_id:String}
      ORDER BY occurred_at ASC, duration_ms DESC LIMIT 400
    SQL
  end

  def deployment_for(span)
    return if span.nil? || span["version"].blank?

    scope = filters.slice("environment").merge("service" => span.fetch("service"), "version" => span.fetch("version"))
    clause, values = where(scope, signal: "deployment", use_time: false)
    @store.select(<<~SQL, values.merge(span_start: span.fetch("occurred_at"))).first
      SELECT occurred_at, service, version, body, attributes FROM telemetry
      WHERE #{clause} AND occurred_at <= toDateTime64({span_start:String}, 3, 'UTC')
      ORDER BY occurred_at DESC LIMIT 1
    SQL
  end

  def releases
    clause, values = where(filters.slice("environment", "service"), signal: nil)
    @store.select(<<~SQL, values).map { |row| row.fetch("version") }
      SELECT version, max(occurred_at) AS recent FROM telemetry
      WHERE #{clause} AND version != '' GROUP BY version ORDER BY recent DESC LIMIT 30
    SQL
  end

  def alert_counts(group)
    grouping = { "all" => "'All matching logs'", "service" => "service", "route" => "route",
                 "version" => "version", "pod" => "pod", "event" => "name" }.fetch(group)
    clause, values = where(filters, signal: "logs")
    @store.select(<<~SQL, values)
      SELECT #{grouping} AS group_name, count() AS value FROM telemetry
      WHERE #{clause} GROUP BY group_name ORDER BY value DESC, group_name LIMIT 101
    SQL
  end

  def log_volume
    scope = filters.slice("environment", "service", "version")
    clause, values = where(scope, signal: "logs")
    @store.select("SELECT count() AS volume FROM telemetry WHERE #{clause}", values).first.fetch("volume").to_i
  end

  private

  def revision_filter(compare)
    return ["", {}] if filters["version"].blank?
    return [" AND version = {primary:String}", { primary: filters["version"] }] if compare.blank?

    [" AND version IN ({primary:String}, {comparison:String})",
      { primary: filters["version"], comparison: string(compare, 120) }]
  end

  def span_series(scope, revisions, bindings)
    clause, values = where(scope, signal: "traces")
    rows = @store.select(<<~SQL, values.merge(bindings))
      SELECT toUnixTimestamp(toStartOfMinute(occurred_at)) AS bucket, version,
        count() AS requests, countIf(status >= 500 AND status < 600) AS errors,
        countIf(status = 429) AS throttled, quantile(0.95)(duration_ms) AS p95
      FROM telemetry WHERE #{clause}#{revisions} AND route != '' AND status >= 100
        AND JSONExtractString(attributes, 'readout.span_kind') = '2'
      GROUP BY bucket, version ORDER BY bucket ASC LIMIT 12001
    SQL
    raise ArgumentError, "Choose a narrower time range or a specific service" if rows.size > 12_000

    rows
  end

  def histogram_series(rows)
    rows.group_by { |row| row.values_at("bucket", "version") }.map do |(bucket, version), samples|
      total = samples.sum { |row| row.fetch("requests").to_i }
      errors = samples.sum { |row| row.fetch("status").to_i.between?(500, 599) ? row.fetch("requests").to_i : 0 }
      throttled = samples.sum { |row| row.fetch("status").to_i == 429 ? row.fetch("requests").to_i : 0 }
      groups = samples.group_by { |row| row.fetch("metric_bounds") }
      # Mixing bucket layouts would make a combined percentile misleading.
      p95 = if groups.one? && total.positive?
        bounds = groups.keys.first
        counts = Array.new(bounds.size + 1, 0)
        samples.each { |row| row.fetch("buckets").each_with_index { |count, index| counts[index] += count.to_i } }
        target = (0.95 * total).ceil
        previous = 0
        index = counts.index { |count| (previous += count) >= target }
        bounds[index]&.*(1000) if index
      end
      { bucket: bucket, version: version, requests: total, errors: errors, throttled: throttled, p95: p95 }
    end
  end

  def services
    clause, values = where(filters.slice("environment"), signal: nil)
    @store.select(<<~SQL, values).map { |row| row.fetch("service") }
      SELECT service, max(occurred_at) AS recent FROM telemetry WHERE #{clause}
      GROUP BY service ORDER BY recent DESC LIMIT 50
    SQL
  end

  def deployments
    clause, values = where(filters.slice("environment", "service"), signal: "deployment")
    @store.select(<<~SQL, values)
      SELECT occurred_at, service, version, body, attributes FROM telemetry WHERE #{clause}
      ORDER BY occurred_at DESC LIMIT 40
    SQL
  end

  def memory
    scope = filters.slice("environment", "service", "version", "pod")
    clause, values = where(scope, signal: "metrics")
    @store.select(<<~SQL, values)
      SELECT toUnixTimestamp(toStartOfMinute(occurred_at)) AS bucket, pod, name, max(value) AS bytes
      FROM telemetry WHERE #{clause}
        AND name IN ('k8s.pod.memory.working_set', 'k8s.pod.memory_limit', 'k8s.pod.memory.limit') AND pod != ''
      GROUP BY bucket, pod, name ORDER BY bucket ASC LIMIT 12000
    SQL
  end

  def jobs
    scope = filters.slice("environment", "service", "version", "pod")
    clause, values = where(scope, signal: "metrics")
    @store.select(<<~SQL, values)
      SELECT toUnixTimestamp(toStartOfMinute(occurred_at)) AS bucket,
        JSONExtractString(attributes, 'messaging.destination.name') AS queue, name, max(value) AS value
      FROM telemetry WHERE #{clause}
        AND name IN ('sidekiq.queue.size', 'sidekiq.queue.latency')
      GROUP BY bucket, queue, name ORDER BY bucket ASC LIMIT 12000
    SQL
  end

  def where(scope, signal:, live: false, use_time: true)
    clauses = ["project_id = {project_id:UInt64}"]
    values = { project_id: @project.id }
    if use_time
      time_column = live ? "received_at" : "occurred_at"
      clauses << "#{time_column} >= fromUnixTimestamp64Milli({start_ms:Int64}) AND #{time_column} < fromUnixTimestamp64Milli({end_ms:Int64})"
      values.merge!(start_ms: (start_at.to_r * 1000).to_i, end_ms: (end_at.to_r * 1000).to_i)
    end
    if signal
      clauses << "signal = {signal:String}"
      values[:signal] = signal
    end
    %w[environment service version route pod severity event].each do |key|
      next if scope[key].blank?

      column = key == "event" ? "name" : key
      clauses << "#{column} = {#{key}:String}"
      values[key.to_sym] = scope[key]
    end
    case scope["status"]
    when "429" then clauses << "status = 429"
    when "4xx" then clauses << "status >= 400 AND status < 500"
    when "5xx" then clauses << "status >= 500 AND status < 600"
    end
    if scope["text"].present?
      clauses << "positionCaseInsensitiveUTF8(body, {text:String}) > 0"
      values[:text] = scope["text"]
    end
    [clauses.join(" AND "), values]
  end

  def parse_time(value)
    Time.iso8601(value.to_s)
  rescue ArgumentError
    raise ArgumentError, "Time filters must be ISO 8601 timestamps"
  end

  def string(value, limit)
    raise ArgumentError, "Invalid filter value" unless value.nil? || value.is_a?(String)

    value.to_s.strip.first(limit)
  end
end
