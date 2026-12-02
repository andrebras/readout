require "test_helper"

class MetricRuleTest < ActiveSupport::TestCase
  test "HTTP metric rules evaluate window-wide request rates and percentiles" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    now = Time.current.change(sec: 0)
    [
      [ 200, 8, [ 4, 4, 0 ] ],
      [ 500, 2, [ 0, 2, 0 ] ]
    ].each do |status, count, buckets|
      Clickhouse.new.insert([ metric_record(now, status: status, count: count, buckets: buckets) ])
    end
    definition = { "source" => "metrics", "metric" => "error_rate", "group" => "version", "filters" => { "environment" => "production" },
      "threshold" => 19.5, "window" => 1, "operator" => "above", "minimum_volume" => 10 }
    evaluator = RuleEvaluation.build(@project, RuleEvaluation.normalize(definition))
    expected = { status: "firing", volume: 10, groups: [ { group: "c9bae27", value: 20.0, status: "firing" } ] }
    assert_equal expected, evaluator.evaluate(at: now)
    assert_equal expected, evaluator.preview(at: now).last.except(:end_at)

    latency = RuleEvaluation.normalize(definition.merge("metric" => "p95", "threshold" => 400))
    assert_equal "ok", RuleEvaluation.build(@project, latency).evaluate(at: now).fetch(:status)
    assert_equal 400.0, RuleEvaluation.build(@project, latency).evaluate(at: now).fetch(:groups).sole.fetch(:value)

    rule = @project.alert_rules.create!(user: @user, name: "Metric rule", definition: RuleEvaluation.normalize(definition))
    RuleRunner.new(at: now).run
    assert_equal 20.0, rule.alert_transitions.sole.value
    RuleRunner.new(at: now + 1.minute).run
    assert_equal "no_data", rule.reload.status
    assert_equal "firing", rule.alert_states.sole.status
  end

  test "uptime rules distinguish failed probes from absent samples" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    now = Time.current.change(sec: 0)
    attributes = { "http.url" => "https://shop.example/health?temporary=test", "http.status_class" => "2xx" }.to_json
    [ [ 200, 1 ], [ 0, 0 ] ].each_with_index do |(status, value), index|
      Clickhouse.new.insert([ {
        project_id: @project.id, environment: "production", signal: "metrics",
        occurred_at: (now - (18 - index).seconds).utc.strftime("%Y-%m-%d %H:%M:%S.%L"),
        service: "probe", status: status, name: "httpcheck.status", value: value, attributes: attributes
      } ])
    end
    definition = RuleEvaluation.normalize("source" => "metrics", "metric" => "uptime", "operator" => "below",
      "threshold" => 99, "window" => 1, "filters" => { "environment" => "production" })
    rule = RuleEvaluation.build(@project, definition)
    result = rule.evaluate(at: now)
    assert_equal "firing", result.fetch(:status)
    assert_equal 50.0, result.fetch(:groups).sole.fetch(:value)
    assert_equal "https://shop.example/health", result.fetch(:groups).sole.fetch(:group)
    assert_equal "no_data", rule.evaluate(at: now + 1.minute).fetch(:status)
  end

  test "a below rule on a gauge fires per group and ignores groups under the minimum volume" do
    definition = RuleEvaluation.normalize("source" => "metrics", "metric" => "gauge", "metric_name" => "queue.workers",
      "metric_unit" => "1", "group" => "service", "operator" => "below", "threshold" => 2, "minimum_volume" => 3, "filters" => {})
    rows = [
      { "group_name" => "api", "value" => 1.0, "samples" => "5" },
      { "group_name" => "jobs", "value" => 4.0, "samples" => "5" },
      { "group_name" => "cron", "value" => 0.0, "samples" => "2" }
    ]
    result = MetricRule.new(@project, definition, store: FakeStore.new { rows }).evaluate(at: Time.current)
    assert_equal "firing", result.fetch(:status)
    assert_equal 12, result.fetch(:volume)
    assert_equal({ "api" => "firing", "jobs" => "ok" }, result.fetch(:groups).to_h { |group| group.values_at(:group, :status) })
  end

  test "metric rule definitions outside the supported options are rejected" do
    valid = { "source" => "metrics", "metric" => "error_rate", "threshold" => 5, "filters" => {} }
    [
      valid.merge("metric" => "cpu"), valid.merge("operator" => "absent"), valid.merge("threshold" => 101),
      valid.merge("minimum_volume" => 0), valid.merge("filters" => nil), valid.merge("group" => "route"),
      valid.merge("metric" => "gauge", "metric_name" => "1bad"),
      valid.merge("metric" => "gauge", "metric_name" => "ok", "metric_unit" => "u" * 25),
      valid.merge("source" => "traces"), "threshold=5"
    ].each do |input|
      assert_raises(ArgumentError, input.inspect) { RuleEvaluation.normalize(input) }
    end
    assert_equal "all", RuleEvaluation.normalize(valid.merge("metric" => "uptime", "group" => "service")).fetch("group")
  end
end
