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

  test "ingestion checks the credential before reading the request" do
    post "/v1/logs", params: log_payload.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unauthorized
    post "/v1/logs", params: "{", headers: { "Authorization" => "Bearer ro_#{'x' * 40}", "Content-Type" => "application/json" }
    assert_response :unauthorized
  end

  test "ingestion accepts only uncompressed OTLP/HTTP JSON" do
    authorization = { "Authorization" => "Bearer #{@token}" }
    post "/v1/logs", params: "protobuf", headers: authorization.merge("Content-Type" => "application/x-protobuf")
    assert_response :unsupported_media_type
    post "/v1/logs", params: "gzip", headers: authorization.merge("Content-Type" => "application/json", "Content-Encoding" => "gzip")
    assert_response :unsupported_media_type
    post "/v1/logs", params: { "resourceLogs" => "not a list" }.to_json, headers: authorization.merge("Content-Type" => "application/json")
    assert_response :bad_request
  end
end
