require "test_helper"

class LogRuleTest < ActiveSupport::TestCase
  test "a count equal to the threshold does not fire and a failed baseline cannot resolve it" do
    definition = LogRule.normalize("threshold" => 5, "filters" => { "status" => "429" })
    example_store = Class.new do
      attr_accessor :volume, :count

      def select(sql, _parameters)
        sql.include?("AS volume") ? [ { "volume" => volume } ] : [ { "group_name" => "All matching logs", "value" => count } ]
      end
    end.new
    example_store.volume = 10
    example_store.count = 5
    rule = LogRule.new(@project, definition, store: example_store)
    assert_equal "ok", rule.evaluate(at: Time.current).fetch(:status)
    example_store.count = 6
    assert_equal "firing", rule.evaluate(at: Time.current).fetch(:status)
    example_store.volume = 0
    assert_equal "no_data", rule.evaluate(at: Time.current).fetch(:status)
  end

  test "an absence rule fires when matching logs stop while the baseline keeps arriving" do
    definition = LogRule.normalize("operator" => "absent", "minimum_volume" => 10, "filters" => { "event" => "checkout.completed" })
    rule = LogRule.new(@project, definition, store: log_store(volume: 50, counts: []))
    result = rule.evaluate(at: Time.current)
    assert_equal "firing", result.fetch(:status)
    assert_equal [ { group: "All matching logs", value: 0, status: "firing" } ], result.fetch(:groups)

    quiet = LogRule.new(@project, definition, store: log_store(volume: 9, counts: []))
    assert_equal "no_data", quiet.evaluate(at: Time.current).fetch(:status)
  end

  test "grouped rules report each group and give up above one hundred groups" do
    definition = LogRule.normalize("group" => "route", "threshold" => 2)
    counts = [ { "group_name" => "/cart", "value" => "3" }, { "group_name" => "/home", "value" => "1" } ]
    result = LogRule.new(@project, definition, store: log_store(volume: 4, counts: counts)).evaluate(at: Time.current)
    assert_equal "firing", result.fetch(:status)
    assert_equal({ "/cart" => "firing", "/home" => "ok" }, result.fetch(:groups).to_h { |group| group.values_at(:group, :status) })

    many = 101.times.map { |index| { "group_name" => "/#{index}", "value" => "1" } }
    result = LogRule.new(@project, definition, store: log_store(volume: 101, counts: many)).evaluate(at: Time.current)
    assert_equal({ status: "too_many_groups", volume: 101, groups: [] }, result)
  end

  test "preview evaluates the six windows that end at the requested time" do
    at = Time.current.change(sec: 0) - 1.hour
    windows = LogRule.new(@project, LogRule.normalize("window" => 5), store: log_store(volume: 1, counts: [])).preview(at: at)
    assert_equal (0..5).map { |step| (at - (5 - step) * 5.minutes).iso8601 }, windows.pluck(:end_at)
  end

  test "rule definitions outside the supported options are rejected" do
    [
      nil, { "group" => "user" }, { "operator" => "below" }, { "threshold" => -1 }, { "threshold" => "many" },
      { "window" => 7 }, { "filters" => "status=429" }, { "filters" => { "status" => "200" } },
      { "filters" => { "service" => "x" * 221 } }, { "operator" => "absent", "minimum_volume" => 0 },
      { "operator" => "absent", "minimum_volume" => 5, "group" => "service" }
    ].each do |input|
      assert_raises(ArgumentError, input.inspect) { LogRule.normalize(input) }
    end
    assert_equal({ "service" => "store" }, LogRule.normalize("filters" => { "service" => "store", "project_id" => "1" }).fetch("filters"))
  end

  private

  def log_store(volume:, counts:)
    FakeStore.new { |sql| sql.include?("AS volume") ? [ { "volume" => volume } ] : counts }
  end
end
