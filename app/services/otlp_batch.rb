class OtlpBatch
  class Invalid < StandardError; end

  FIELDS = {
    "logs" => %w[resourceLogs scopeLogs logRecords rejectedLogRecords],
    "traces" => %w[resourceSpans scopeSpans spans rejectedSpans],
    "metrics" => %w[resourceMetrics scopeMetrics metrics rejectedDataPoints]
  }.freeze
  PRIVATE_ATTRIBUTE = /password|secret|token|authorization|cookie|headers?|query|request\.body|response\.body|db\.(statement|query\.text)|email/i
  MAX_ROWS = 5_000
  NO_RECORDED_VALUE = 1

  attr_reader :rows

  def initialize(key, signal, data)
    @key = key
    @signal = signal
    @rejected = 0
    @rows = []
    @now = Time.now.utc
    raise Invalid unless data.is_a?(Hash)
    resource_key, scope_key, record_key, @reject_field = FIELDS.fetch(signal)
    entries(data, resource_key).each do |resource|
      attributes = unpack_attributes(resource.dig("resource", "attributes"))
      entries(resource, scope_key).each do |scope|
        entries(scope, record_key).each do |record|
          case signal
          when "logs" then append { log_row(resource_attributes: attributes, record: record) }
          when "traces" then add_span(attributes, record)
          when "metrics" then add_metric(attributes, record)
          end
        end
      end
    end
  rescue TypeError
    raise Invalid
  end

  def response
    return {} if @rejected.zero?

    { partialSuccess: { @reject_field => @rejected.to_s, errorMessage: "Some records were outside supported limits or formats" } }
  end

  private

  def entries(container, key)
    collection = container.fetch(key, [])
    raise Invalid unless collection.is_a?(Array) && collection.all?(Hash)

    collection
  end

  def append
    raise Invalid if @rows.length + @rejected >= MAX_ROWS

    @rows << yield
  rescue ArgumentError, RangeError
    @rejected += 1
  end

  def common(resource, attributes, timestamp, signal = @signal)
    time = timestamp ? Time.at(Rational(Integer(timestamp), 1_000_000_000)).utc : @now
    raise ArgumentError unless time.between?(@now - 14.days, @now + 5.minutes)

    {
      project_id: @key.project_id, environment: @key.environment, signal: signal, occurred_at: date(time),
      service: limited(resource["service.name"].presence || "unknown_service", 160),
      version: limited(resource["service.version"], 120),
      pod: limited(resource["k8s.pod.name"] || resource["service.instance.id"], 160),
      route: limited(attributes["http.route"], 220),
      status: Integer(attributes["http.response.status_code"] || attributes["http.status_code"] || 0).clamp(0, 999),
      attributes: resource.merge(attributes).except("readout.project_id", "deployment.environment.name", "deployment.environment").to_json
    }
  end

  def log_row(resource_attributes:, record:)
    attributes = unpack_attributes(record["attributes"])
    name = limited(record["eventName"].presence || attributes["event.name"], 160)
    signal = name == "deployment.completed" ? "deployment" : "logs"
    fingerprint_exception(attributes) if attributes["exception.type"].present?
    common(resource_attributes, attributes, record["timeUnixNano"].presence || record["observedTimeUnixNano"].presence, signal).merge(
      name: name, severity: limited(record["severityText"], 30),
      body: limited(any_value(record["body"]), 4_000), trace_id: hex_id(record["traceId"], 32),
      span_id: hex_id(record["spanId"], 16)
    )
  end

  def add_span(resource, record)
    append { span_row(resource_attributes: resource, record: record) }
    entries(record, "events").each do |event|
      next unless event["name"] == "exception"

      attributes = unpack_attributes(event["attributes"])
      next if attributes["exception.type"].blank?

      fingerprint_exception(attributes)
      append do
        common(resource, attributes, event["timeUnixNano"].presence || record["startTimeUnixNano"], "exception").merge(
          name: "exception", severity: "ERROR", body: limited(attributes["exception.message"], 500),
          trace_id: hex_id(record["traceId"], 32), span_id: hex_id(record["spanId"], 16)
        )
      end
    end
  end

  def fingerprint_exception(attributes)
    trace = attributes.delete("exception.stacktrace").to_s
    frame = trace[%r{(?:^|/|\s)(app/[a-zA-Z0-9_/.]+\.rb)(?::[0-9]+)?}, 1]
    attributes["readout.exception.frame"] = limited(frame, 180)
  end

  def span_row(resource_attributes:, record:)
    attributes = unpack_attributes(record["attributes"])
    attributes["readout.span_kind"] = limited(record["kind"], 4)
    start = Integer(record.fetch("startTimeUnixNano"))
    duration = Integer(record.fetch("endTimeUnixNano")) - start
    raise ArgumentError if duration.negative?

    trace_id = hex_id(record["traceId"], 32)
    span_id = hex_id(record["spanId"], 16)
    raise ArgumentError if trace_id.empty? || span_id.empty?

    common(resource_attributes, attributes, start).merge(
      name: limited(record["name"], 220), trace_id: trace_id, span_id: span_id,
      parent_span_id: hex_id(record["parentSpanId"], 16), duration_ms: duration.fdiv(1_000_000),
      severity: record.dig("status", "code").to_s == "2" ? "ERROR" : "",
      body: limited(attributes["error.type"], 180)
    )
  rescue KeyError
    raise ArgumentError
  end

  def add_metric(resource, metric)
    metric_type = %w[gauge sum histogram].find { |kind| metric[kind].is_a?(Hash) }
    if metric_type.nil?
      unsupported = %w[exponentialHistogram summary].find { |kind| metric[kind].is_a?(Hash) }
      @rejected += unsupported ? entries(metric[unsupported], "dataPoints").size : 1
      return
    end

    entries(metric[metric_type], "dataPoints").each do |point|
      next if (point["flags"].to_i & NO_RECORDED_VALUE).positive?

      append { metric_row(resource, metric, metric_type, point) }
    end
  end

  def metric_row(resource, metric, metric_type, point)
    attributes = unpack_attributes(point["attributes"])
    attributes["readout.metric_type"] = metric_type
    attributes["unit"] = limited(metric["unit"], 24)
    attributes["readout.temporality"] = metric.dig(metric_type, "aggregationTemporality").to_i
    raise ArgumentError if Array(point["explicitBounds"]).size > 160
    bounds = Array(point["explicitBounds"]).map { |value| finite(value) }
    buckets = Array(point["bucketCounts"]).map { |value| Integer(value) }
    count = Integer(point["count"] || 0)
    if metric_type == "histogram"
      raise ArgumentError unless count >= 0 && buckets.size == bounds.size + 1 &&
        bounds.each_cons(2).all? { |left, right| left < right } && buckets.all? { |bucket| bucket >= 0 } && buckets.sum == count
    end
    common(resource, attributes, point["timeUnixNano"], "metrics").merge(
      name: limited(metric["name"], 180),
      value: finite(point["asDouble"] || point["asInt"] || point["sum"] || 0),
      metric_count: count, metric_bounds: bounds, metric_buckets: buckets
    )
  end

  def finite(value)
    number = Float(value)
    raise ArgumentError unless number.finite?

    number
  end

  def unpack_attributes(input)
    return {} unless input.is_a?(Array)

    input.first(60).each_with_object({}) do |item, attributes|
      next unless item.is_a?(Hash)
      key = limited(item["key"], 120)
      next if key.empty? || key.match?(PRIVATE_ATTRIBUTE)

      value = limited(any_value(item["value"]), key == "exception.stacktrace" ? 4_000 : 500)
      value = safe_url(value) if %w[http.url url.full].include?(key)
      attributes[key] = value
    end
  end

  def safe_url(value)
    uri = URI.parse(value)
    return "" unless uri.is_a?(URI::HTTP) && uri.host.present?

    uri.user = uri.password = uri.query = uri.fragment = nil
    uri.to_s
  rescue URI::InvalidURIError, URI::InvalidComponentError
    ""
  end

  def any_value(value)
    return unless value.is_a?(Hash)

    %w[stringValue intValue doubleValue boolValue].each do |key|
      return value[key] if value.key?(key) && !value[key].is_a?(Array) && !value[key].is_a?(Hash)
    end
    "[structured value]" if value.key?("kvlistValue") || value.key?("arrayValue")
  end

  def limited(value, limit)
    value.to_s.scrub.first(limit)
  end

  def hex_id(value, size)
    value = value.to_s.downcase
    value.size == size && value.match?(/\A[0-9a-f]+\z/) && value.match?(/[1-9a-f]/) ? value : ""
  end

  def date(time)
    time.strftime("%Y-%m-%d %H:%M:%S.%L")
  end
end
