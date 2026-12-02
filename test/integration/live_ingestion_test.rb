require "test_helper"

class LiveIngestionTest < ActionDispatch::IntegrationTest
  test "live OTLP ingestion, scoped log read, and historical preview share the same records" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    post "/v1/logs", params: log_payload.to_json,
      headers: { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    assert_response :success
    sign_in
    get "/api/projects/#{@project.id}/logs", params: { environment: "production", status: "429", live: "1" }
    assert_response :success
    assert_equal [ 429 ], response.parsed_body.fetch("records").pluck("status")
    get "/api/projects/#{@project.id}/logs", params: { environment: "staging" }
    assert_response :success
    assert_empty response.parsed_body.fetch("records")
    post "/api/projects/#{@project.id}/rules/preview", params: { definition: { threshold: 1, filters: { status: "429" } } }, as: :json
    assert_response :success
    window = response.parsed_body.fetch("windows").last
    assert_equal "ok", window.fetch("status")
    assert_equal 1, window.fetch("groups").first.fetch("value")
  end
end
