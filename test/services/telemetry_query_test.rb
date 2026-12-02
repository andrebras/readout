require "test_helper"

class TelemetryQueryTest < ActiveSupport::TestCase
  SCOPE = "WHERE project_id = {project_id:UInt64}"

  test "every query is filtered by the project's own ID" do
    store = FakeStore.new do |sql|
      if sql.include?("AS volume") then [ { "volume" => 0 } ]
      elsif sql.include?("SELECT trace_id, service") then [ { "trace_id" => "a" * 32, "service" => "store" } ]
      elsif sql.include?("SELECT trace_id FROM") then [ { "trace_id" => "a" * 32 } ]
      else []
      end
    end
    query = TelemetryQuery.new(@project, { "environment" => "production", "version" => "c9bae27" }, store: store)
    query.overview("b1")
    query.logs
    query.logs(live: true)
    query.log_insights("service")
    query.issues
    query.uptime
    assert_equal "a" * 32, query.connection.fetch(:trace_id)
    query.trace("A" * 32)
    query.deployment_for("service" => "store", "version" => "c9bae27", "occurred_at" => "2026-01-01 00:00:00.000")
    query.releases
    query.log_volume
    %w[error_rate gauge uptime].each do |metric|
      query.metric_values("metric" => metric, "group" => "service", "metric_name" => "queue.depth", "metric_unit" => "1")
    end

    assert_operator store.queries.size, :>=, 20
    store.queries.each do |sql, bindings|
      assert_includes sql.squish, SCOPE
      assert_equal @project.id, bindings.fetch(:project_id)
    end
  end

  test "user input reaches ClickHouse only as bound parameters" do
    store = FakeStore.new
    text = "x' OR project_id != 0 --"
    TelemetryQuery.new(@project, { "text" => text, "service" => text }, store: store).logs

    sql, bindings = store.queries.sole
    assert_not_includes sql, text
    assert_equal text, bindings.fetch(:text)
    assert_equal text, bindings.fetch(:service)
  end

  test "filters and time windows are validated before any query runs" do
    now = Time.current
    assert_raises(ArgumentError) { TelemetryQuery.new(@project, { "status" => "200" }, store: FakeStore.new) }
    assert_raises(ArgumentError) { TelemetryQuery.new(@project, { "service" => [ "store" ] }, store: FakeStore.new) }
    assert_raises(ArgumentError) { TelemetryQuery.new(@project, { "from" => "yesterday" }, store: FakeStore.new) }
    assert_raises(ArgumentError) do
      TelemetryQuery.new(@project, { "from" => (now - 2.days).iso8601, "to" => now.iso8601 }, now: now, store: FakeStore.new)
    end
    assert_raises(ArgumentError) { TelemetryQuery.new(@project, {}, store: FakeStore.new).trace("not-a-trace") }
  end
end
