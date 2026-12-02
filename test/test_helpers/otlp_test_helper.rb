# Synthetic OTLP (OpenTelemetry Protocol) payloads and ClickHouse rows for tests.
module OtlpTestHelper
  private

  def metric_record(now, status:, count:, buckets:)
    {
      project_id: @project.id, environment: "production", signal: "metrics", occurred_at: (now - 8.seconds).utc.strftime("%Y-%m-%d %H:%M:%S.%L"),
      service: "store", version: "c9bae27", status: status, name: "http.server.request.duration",
      metric_bounds: [ 0.2, 0.4 ], metric_buckets: buckets, metric_count: count,
      attributes: { "readout.temporality" => "1", "unit" => "s" }.to_json
    }
  end

  def log_payload
    properties = {
      "http.route" => "/api/publish", "http.response.status_code" => "429",
      "http.request.header.authorization" => "synthetic", "readout.project_id" => @other.id.to_s
    }
    {
      "resourceLogs" => [ { "resource" => { "attributes" => otlp_fields(
        "service.name" => "store", "service.version" => "c9bae27", "deployment.environment.name" => "staging"
      ) }, "scopeLogs" => [ { "logRecords" => [ {
        "timeUnixNano" => (Time.current.to_i - 3).to_s + "000000000",
        "eventName" => "throttle", "traceId" => "a" * 32, "spanId" => "b" * 16,
        "body" => { "stringValue" => "Throttled" }, "attributes" => otlp_fields(properties)
      } ] } ] } ]
    }
  end

  def otlp_fields(values)
    values.map { |key, value| { "key" => key, "value" => { "stringValue" => value } } }
  end
end
