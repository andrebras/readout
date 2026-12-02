require "test_helper"

class RuleRunnerTest < ActiveSupport::TestCase
  test "the live evaluator writes one transition per state change" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    now = Time.current.change(sec: 0)
    payload = log_payload
    record = payload.fetch("resourceLogs").first.fetch("scopeLogs").first.fetch("logRecords").first
    record["timeUnixNano"] = ((now - 8.seconds).to_i * 1_000_000_000).to_s
    Clickhouse.new.insert(OtlpBatch.new(@key, "logs", payload).rows)
    rule = @project.alert_rules.create!(user: @user, name: "Rollout spike",
      definition: LogRule.normalize("threshold" => 0, "window" => 1, "filters" => { "status" => "429" }))
    RuleRunner.new(at: now).run
    RuleRunner.new(at: now).run
    assert_equal "firing", rule.reload.status
    assert_equal [ "firing" ], rule.alert_transitions.order(:id).pluck(:status)

    RuleRunner.new(at: now + 1.minute).run
    assert_equal "no_data", rule.reload.status
    assert_equal [ "firing" ], rule.alert_transitions.order(:id).pluck(:status)

    record["timeUnixNano"] = ((now + 90.seconds).to_i * 1_000_000_000).to_s
    record["attributes"] = otlp_fields("http.response.status_code" => "200")
    Clickhouse.new.insert(OtlpBatch.new(@key, "logs", payload).rows)
    RuleRunner.new(at: now + 2.minutes).run
    assert_equal "ok", rule.reload.status
    assert_equal %w[firing ok], rule.alert_transitions.order(:id).pluck(:status)
  end

  test "a rule that cannot be evaluated does not stop the others, and disabled or evaluated rules are skipped" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    now = Time.current.change(sec: 0)
    rules = {
      broken: { definition: LogRule.normalize({}).merge("filters" => { "status" => "200" }) },
      disabled: { definition: LogRule.normalize({}), enabled: false, status: "disabled" },
      evaluated: { definition: LogRule.normalize({}), status: "ok", evaluated_at: now },
      healthy: { definition: LogRule.normalize({}) }
    }.to_h { |name, attributes| [ name, @project.alert_rules.create!(user: @user, name: name, **attributes) ] }

    RuleRunner.new(at: now).run
    assert_equal({ broken: "pending", disabled: "disabled", evaluated: "ok", healthy: "no_data" },
      rules.transform_values { |rule| rule.reload.status })
    assert_nil rules.fetch(:broken).evaluated_at
    assert_equal now, rules.fetch(:healthy).evaluated_at
  end
end
