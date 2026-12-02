require "test_helper"

class ProjectIsolationTest < ActionDispatch::IntegrationTest
  test "telemetry from a project with the same name and environment never shows up in another" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    other_key = @other.ingest_keys.create!(name: "Collector", environment: "production", digest: IngestKey.digest_for("ro_#{'o' * 40}"))
    foreign = log_payload
    foreign.dig("resourceLogs", 0, "resource", "attributes").find { |field| field["key"] == "service.version" }["value"]["stringValue"] = "deadbee"
    foreign.dig("resourceLogs", 0, "scopeLogs", 0, "logRecords", 0)["traceId"] = "c" * 32
    Clickhouse.new.insert(OtlpBatch.new(@key, "logs", log_payload).rows + OtlpBatch.new(other_key, "logs", foreign).rows)

    sign_in
    get "/api/projects/#{@project.id}/logs", params: { environment: "production" }
    assert_response :success
    assert_equal [ "a" * 32 ], response.parsed_body.fetch("records").pluck("trace_id")
    get "/api/projects/#{@project.id}/releases", params: { environment: "production" }
    assert_equal [ "c9bae27" ], response.parsed_body.fetch("releases")
    get "/api/projects/#{@project.id}/logs", params: { environment: "production", text: "Throttled", group: "version" }
    assert_equal [ "c9bae27" ], response.parsed_body.fetch("groups").pluck("group_name")
    get "/api/projects/#{@other.id}/logs", params: { environment: "production" }
    assert_response :not_found
  end
end
