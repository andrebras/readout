require "test_helper"

class AlertEventsControllerTest < ActionDispatch::IntegrationTest
  test "legacy transitions remain visible and are isolated by project" do
    rule = @project.alert_rules.create!(user: @user, name: "Original", definition: LogRule.normalize({}))
    event = rule.alert_transitions.create!(group_name: "test", status: "firing", value: 2)
    outsider = @other.alert_rules.create!(user: @user, name: "Outside", definition: LogRule.normalize({}))
    hidden = outsider.alert_transitions.create!(group_name: "test", status: "firing", value: 2)
    sign_in
    get "/api/projects/#{@project.id}/alert_events"
    assert_response :success
    assert_equal [ event.id ], response.parsed_body.fetch("events").pluck("id")
    get "/api/projects/#{@project.id}/alert_events/#{hidden.id}"
    assert_response :not_found
    get "/api/projects/#{@other.id}/alert_events/#{hidden.id}"
    assert_response :not_found
    get "/api/projects/#{@project.id}/alert_events/#{event.id}"
    assert_response :success
    assert_nil response.parsed_body.fetch("evidence")
  end

  test "a firing alert preserves its original window, definition and matching group samples after edits and late arrivals" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    now = Time.current.change(sec: 0)
    definition = LogRule.normalize("threshold" => 1, "window" => 5, "group" => "version",
      "filters" => { "status" => "429", "environment" => "production" })
    rule = @project.alert_rules.create!(user: @user, name: "Original rollout", definition: definition)
    Clickhouse.new.insert([ log("canary", "first", now), log("canary", "second", now),
      log("stable", "baseline", now), log("canary", "nonmatch", now).merge(status: 200) ])
    RuleRunner.new(at: now).run
    alert = rule.alert_transitions.sole
    rule.update!(name: "Renamed", definition: definition.merge("threshold" => 8))
    Clickhouse.new.insert([ log("canary", "late", now) ])
    sign_in
    get "/api/projects/#{@project.id}/alert_events/#{alert.id}"
    assert_response :success
    result = response.parsed_body
    assert_equal "Original rollout", result.dig("event", "rule_name")
    assert_equal "canary", result.dig("event", "group_name")
    assert_equal 2, result.dig("event", "value")
    assert_equal 1, result.dig("evidence", "definition", "threshold")
    assert_equal now.iso8601, result.dig("evidence", "window", "to")
    assert_equal 2, result.fetch("expected_samples")
    assert_equal %w[first second], result.fetch("samples").pluck("body").sort
  end

  test "an HTTP metric transition captures the metric inputs and related traces" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    now = Time.current.change(sec: 0)
    row = log("canary", "", now).merge(status: 500)
    Clickhouse.new.insert([
      row.merge(signal: "metrics", name: "http.server.request.duration", metric_count: 8,
        metric_bounds: [ 0.1 ], metric_buckets: [ 8, 0 ], attributes: { "unit" => "s", "readout.temporality" => "1" }.to_json),
      row.merge(signal: "traces", name: "GET /", trace_id: "a" * 32, attributes: { "readout.span_kind" => "2" }.to_json)
    ])
    definition = MetricRule.normalize("metric" => "error_rate", "group" => "service", "threshold" => 50,
      "window" => 5, "filters" => { "environment" => "production" })
    rule = @project.alert_rules.create!(user: @user, name: "Errors", definition: definition)
    RuleRunner.new(at: now).run
    sign_in
    get "/api/projects/#{@project.id}/alert_events/#{rule.alert_transitions.sole.id}"
    assert_response :success
    result = response.parsed_body
    assert_equal 100, result.dig("event", "value")
    assert_equal 2, result.fetch("expected_samples")
    assert_equal %w[metrics traces], result.fetch("samples").pluck("signal").sort
  end

  private

  def log(version, body, now)
    { project_id: @project.id, environment: "production", signal: "logs", service: "store", version: version,
      occurred_at: (now - 8.seconds).utc.strftime("%Y-%m-%d %H:%M:%S.%L"), body: body, status: 429 }
  end
end
