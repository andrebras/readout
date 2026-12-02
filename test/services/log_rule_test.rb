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
end
