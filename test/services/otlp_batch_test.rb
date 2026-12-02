require "test_helper"

class OtlpBatchTest < ActiveSupport::TestCase
  test "OTLP uses the credential scope and strips sensitive attributes" do
    batch = OtlpBatch.new(@key, "logs", log_payload)
    assert_equal({}, batch.response)
    row = batch.rows.first
    assert_equal @project.id, row.fetch(:project_id)
    assert_equal "production", row.fetch(:environment)
    assert_equal 429, row.fetch(:status)
    assert_equal "a" * 32, row.fetch(:trace_id)
    attrs = JSON.parse(row.fetch(:attributes))
    assert_equal "/api/publish", attrs.fetch("http.route")
    assert_not attrs.key?("http.request.header.authorization")
    assert_not attrs.key?("readout.project_id")
    assert_not attrs.key?("deployment.environment.name")
  end
end
