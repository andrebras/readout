require "test_helper"

class TelemetryControllerTest < ActionDispatch::IntegrationTest
  test "exceptions from logs and spans aggregate by service and normalized frame" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    payload = log_payload
    record = payload.fetch("resourceLogs").sole.fetch("scopeLogs").sole.fetch("logRecords").sole
    exception = otlp_fields("exception.type" => "RuntimeError", "exception.stacktrace" => "/build/service/app/jobs/sync_job.rb:23:in `perform'")
    record.fetch("attributes").concat(exception)
    log = OtlpBatch.new(@key, "logs", payload).rows.sole
    spans = { "resourceSpans" => [ { "resource" => payload.fetch("resourceLogs").sole.fetch("resource"),
      "scopeSpans" => [ { "spans" => [ { "startTimeUnixNano" => record["timeUnixNano"],
        "endTimeUnixNano" => (record.fetch("timeUnixNano").to_i + 100_000_000).to_s,
        "traceId" => record["traceId"], "spanId" => record["spanId"], "name" => "sync job",
        "events" => [ { "name" => "exception", "attributes" => exception } ] } ] } ] } ] }
    Clickhouse.new.insert([ log ] + OtlpBatch.new(@key, "traces", spans).rows)
    sign_in
    get "/api/projects/#{@project.id}/issues", params: { environment: "production" }
    assert_response :success
    issue = response.parsed_body.fetch("issues").sole
    assert_equal "RuntimeError", issue.fetch("type")
    assert_equal "app/jobs/sync_job.rb", issue.fetch("frame")
    assert_equal 1, issue.fetch("occurrences").to_i
    assert_equal "a" * 32, issue.fetch("sample_trace_id")
  end
end
