require_relative "test_helper"

class ReadoutTest < ActionDispatch::IntegrationTest
  setup do
    @issuer = "https://issuer.example"
    @previous_issuer = ENV["OIDC_ISSUER"]
    ENV["OIDC_ISSUER"] = @issuer
    @workspace = Workspace.create!(name: "Store operators")
    @project = @workspace.projects.create!(name: "Store")
    @user = User.create!(subject: "#{@issuer}|operator", name: "Operator")
    @workspace.memberships.create!(user: @user, role: "editor")
    @other = Workspace.create!(name: "Another company").projects.create!(name: "Store")
    @token = "ro_#{SecureRandom.urlsafe_base64(32)}"
    @key = @project.ingest_keys.create!(name: "Collector", environment: "production", digest: IngestKey.digest_for(@token))
  end

  teardown do
    ENV["OIDC_ISSUER"] = @previous_issuer
  end

  test "authorization isolates projects with identical names on every read path" do
    get "/api/projects/#{@project.id}/logs"
    assert_response :unauthorized
    sign_in
    %w[overview logs releases rules traces/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa].each do |endpoint|
      get "/api/projects/#{@other.id}/#{endpoint}"
      assert_response :not_found
    end
    post "/api/projects/#{@other.id}/rules/preview", params: { definition: {} }, as: :json
    assert_response :not_found
    get "/api/session"
    assert_response :success
    assert_equal [ @project.id ], response.parsed_body.fetch("workspaces").flat_map { |workspace| workspace.fetch("projects") }.pluck("id")
  end

  test "a viewer can read configuration and cannot create alerts or ingestion keys" do
    @workspace.memberships.find_by!(user: @user).update!(role: "viewer")
    sign_in
    get "/api/projects/#{@project.id}/rules"
    assert_response :success
    post "/api/projects/#{@project.id}/rules", params: { name: "Test", definition: {} }, as: :json
    assert_response :forbidden
    post "/api/projects/#{@project.id}/ingest_keys", params: { name: "Test", environment: "production" }, as: :json
    assert_response :forbidden
  end

  test "restricted projects use explicit viewer and editor grants" do
    @project.update!(restricted: true)
    membership = @workspace.memberships.find_by!(user: @user)
    sign_in
    get "/api/projects/#{@project.id}/rules"
    assert_response :not_found
    get "/api/session"
    assert_empty response.parsed_body.fetch("workspaces").first.fetch("projects")

    grant = @project.project_grants.create!(membership: membership, role: "viewer")
    get "/api/projects/#{@project.id}/rules"
    assert_response :success
    post "/api/projects/#{@project.id}/rules", params: { name: "Restricted", definition: {} }, as: :json
    assert_response :forbidden

    grant.update!(role: "editor")
    post "/api/projects/#{@project.id}/rules", params: { name: "Restricted", definition: {} }, as: :json
    assert_response :created
    get "/api/projects/#{@project.id}/access"
    assert_response :forbidden

    membership.destroy!
    assert_not ProjectGrant.exists?(grant.id)
    get "/api/projects/#{@project.id}/rules"
    assert_response :not_found
  end

  test "a workspace admin can grant restricted access only to workspace members" do
    @workspace.memberships.find_by!(user: @user).update!(role: "admin")
    member = User.create!(subject: "#{@issuer}|member", name: "Member")
    membership = @workspace.memberships.create!(user: member, role: "viewer")
    outsider = User.create!(subject: "#{@issuer}|outsider", name: "Outsider")
    sign_in

    patch "/api/projects/#{@project.id}/access", params: { restricted: true }, as: :json
    assert_response :success
    assert @project.reload.restricted
    put "/api/projects/#{@project.id}/access/#{outsider.id}", params: { role: "editor" }, as: :json
    assert_response :not_found
    put "/api/projects/#{@project.id}/access/#{member.id}", params: { role: "editor" }, as: :json
    assert_response :success
    assert_equal "editor", @project.project_grants.find_by!(membership: membership).role
    put "/api/projects/#{@project.id}/access/#{member.id}", params: { role: nil }, as: :json
    assert_response :success
    assert_empty @project.project_grants
  end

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

  test "ingestion rejects revoked credentials and reports invalid OTLP" do
    headers = { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    post "/v1/logs", params: "{", headers: headers
    assert_response :bad_request
    @key.update!(revoked_at: Time.current)
    post "/v1/logs", params: log_payload.to_json, headers: headers
    assert_response :unauthorized
  end

  test "live OTLP ingestion, scoped log read, and historical preview share the same records" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    post "/v1/logs", params: log_payload.to_json,
      headers: { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    assert_response :success
    sign_in
    get "/api/projects/#{@project.id}/logs", params: { environment: "production", status: "429", live: "1" }
    assert_response :success
    assert_equal [ 429 ], response.parsed_body.fetch("records").pluck("status")
    get "/api/projects/#{@project.id}/logs", params: { environment: "staging" }
    assert_response :success
    assert_empty response.parsed_body.fetch("records")
    post "/api/projects/#{@project.id}/rules/preview", params: { definition: { threshold: 1, filters: { status: "429" } } }, as: :json
    assert_response :success
    window = response.parsed_body.fetch("windows").last
    assert_equal "ok", window.fetch("status")
    assert_equal 1, window.fetch("groups").first.fetch("value")
  end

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

  test "exceptions from logs and spans aggregate by service and normalized frame" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    payload = log_payload
    record = payload.fetch("resourceLogs").sole.fetch("scopeLogs").sole.fetch("logRecords").sole
    exception = otlp_fields("exception.type" => "RuntimeError", "exception.stacktrace" => "/build/service/app/jobs/sync_job.rb:23:in `perform'")
    record.fetch("attributes").concat(exception)
    log = OtlpBatch.new(@key, "logs", payload).rows.sole
    spans = { "resourceSpans" => [ { "resource" => payload.fetch("resourceLogs").sole.fetch("resource"),
      "scopeSpans" => [ { "spans" => [ { "startTimeUnixNano" => record["timeUnixNano"],
        "endTimeUnixNano" => (record.fetch("timeUnixNano").to_i + 100_000_000).to_s,
        "traceId" => record["traceId"], "spanId" => record["spanId"], "name" => "sync job",
        "events" => [ { "name" => "exception", "attributes" => exception } ] } ] } ] } ] }
    Clickhouse.new.insert([ log ] + OtlpBatch.new(@key, "traces", spans).rows)
    sign_in
    get "/api/projects/#{@project.id}/issues", params: { environment: "production" }
    assert_response :success
    issue = response.parsed_body.fetch("issues").sole
    assert_equal "RuntimeError", issue.fetch("type")
    assert_equal "app/jobs/sync_job.rb", issue.fetch("frame")
    assert_equal 1, issue.fetch("occurrences").to_i
    assert_equal "a" * 32, issue.fetch("sample_trace_id")
  end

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

  private

  def metric_record(now, status:, count:, buckets:)
    {
      project_id: @project.id, environment: "production", signal: "metrics", occurred_at: (now - 8.seconds).utc.strftime("%Y-%m-%d %H:%M:%S.%L"),
      service: "store", version: "c9bae27", status: status, name: "http.server.request.duration",
      metric_bounds: [ 0.2, 0.4 ], metric_buckets: buckets, metric_count: count,
      attributes: { "readout.temporality" => "1", "unit" => "s" }.to_json
    }
  end

  def sign_in
    identity = OmniAuth::AuthHash.new(uid: "operator", info: { name: "Operator" })
    get "/auth/openid_connect/callback", env: { "omniauth.auth" => identity }
    assert_response :see_other
  end

  def log_payload
    properties = {
      "http.route" => "/api/publish", "http.response.status_code" => "429",
      "http.request.header.authorization" => "synthetic", "readout.project_id" => @other.id.to_s
    }
    {
      "resourceLogs" => [ { "resource" => { "attributes" => otlp_fields(
        "service.name" => "store", "service.version" => "c9bae27", "deployment.environment.name" => "staging"
      ) }, "scopeLogs" => [ { "logRecords" => [ {
        "timeUnixNano" => (Time.current.to_i - 3).to_s + "000000000",
        "eventName" => "throttle", "traceId" => "a" * 32, "spanId" => "b" * 16,
        "body" => { "stringValue" => "Throttled" }, "attributes" => otlp_fields(properties)
      } ] } ] } ]
    }
  end

  def otlp_fields(values)
    values.map { |key, value| { "key" => key, "value" => { "stringValue" => value } } }
  end
end
