require "test_helper"

class IngestControllerTest < ActionDispatch::IntegrationTest
  test "ingestion rejects revoked credentials and reports invalid OTLP" do
    headers = { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    post "/v1/logs", params: "{", headers: headers
    assert_response :bad_request
    @key.update!(revoked_at: Time.current)
    post "/v1/logs", params: log_payload.to_json, headers: headers
    assert_response :unauthorized
  end
end
