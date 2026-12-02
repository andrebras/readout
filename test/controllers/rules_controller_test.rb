require "test_helper"

class RulesControllerTest < ActionDispatch::IntegrationTest
  test "editing a rule cancels pending delivery while preserving delivered history" do
    sign_in
    rule = @project.alert_rules.create!(user: @user, name: "Before", definition: LogRule.normalize({}), status: "firing")
    pending = rule.alert_transitions.create!(group_name: "a", status: "firing", value: 2)
    delivered = rule.alert_transitions.create!(group_name: "b", status: "firing", value: 3, delivered_at: Time.current)
    rule.alert_states.create!(group_name: "a", status: "firing", value: 2)
    patch "/api/projects/#{@project.id}/rules/#{rule.id}", params: { name: "After", definition: { threshold: 4 } }, as: :json
    assert_response :success
    assert_equal "pending", rule.reload.status
    assert_equal 4, rule.definition.fetch("threshold")
    assert_empty rule.alert_states
    assert pending.reload.cancelled_at
    assert_nil delivered.reload.cancelled_at
  end

  test "Slack rules can use only a destination configured for their own project" do
    sign_in
    original = ENV["READOUT_SLACK_DESTINATIONS"]
    ENV["READOUT_SLACK_DESTINATIONS"] = { @project.id => { "app-on-call" => "https://hooks.slack.com/services/TEAM/HOOK/PLACEHOLDER" },
      @other.id => { "other-on-call" => "https://hooks.slack.com/services/TEAM/OTHER/PLACEHOLDER" } }.to_json
    get "/api/projects/#{@project.id}/rules"
    assert_response :success
    assert_equal [ "app-on-call" ], response.parsed_body.fetch("destinations")
    post "/api/projects/#{@project.id}/rules", params: { name: "Foreign", definition: { destination: "other-on-call" } }, as: :json
    assert_response :unprocessable_entity
    post "/api/projects/#{@project.id}/rules", params: { name: "Local", definition: { destination: "app-on-call" } }, as: :json
    assert_response :created
    assert_equal "app-on-call", response.parsed_body.fetch("definition").fetch("destination")
  ensure
    ENV["READOUT_SLACK_DESTINATIONS"] = original
  end
end
