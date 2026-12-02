require "test_helper"

class IngestKeyTest < ActiveSupport::TestCase
  test "keys are stored as a SHA-256 digest of the token, never the token" do
    assert_equal Digest::SHA256.hexdigest(@token), @key.digest
    assert_not_includes @key.attributes.values.map(&:to_s), @token
  end

  test "authentication accepts only a well-formed bearer token for a live key" do
    assert_equal @key, IngestKey.authenticate("Bearer #{@token}")
    assert_nil IngestKey.authenticate(@token)
    assert_nil IngestKey.authenticate("Basic #{@token}")
    assert_nil IngestKey.authenticate("Bearer ro_short")
    assert_nil IngestKey.authenticate("Bearer #{@token}x")
    assert_nil IngestKey.authenticate("Bearer #{@key.digest}")
    assert_nil IngestKey.authenticate(nil)

    @key.update!(revoked_at: Time.current)
    assert_nil IngestKey.authenticate("Bearer #{@token}")
  end

  test "the environment must be a short label" do
    assert_not @project.ingest_keys.new(name: "Key", environment: "prod env", digest: "x").valid?
    assert_not @project.ingest_keys.new(name: "Key", environment: "-prod", digest: "x").valid?
    assert @project.ingest_keys.new(name: "Key", environment: "eu-west.1_prod", digest: "x").valid?
  end
end
