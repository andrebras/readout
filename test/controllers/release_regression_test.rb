require "test_helper"

class ReleaseRegressionTest < ActionDispatch::IntegrationTest
  test "release comparison is scoped to the user's project and requires a distinct baseline" do
    sign_in
    get "/api/projects/#{@other.id}/regressions", params: comparison
    assert_response :not_found
    get "/api/projects/#{@project.id}/regressions", params: comparison.merge(compare: "canary")
    assert_response :unprocessable_entity
    get "/api/projects/#{@project.id}/regressions", params: comparison.except(:environment)
    assert_response :unprocessable_entity
  end

  test "release comparison ranks regressions and distinguishes new and returning exception groups" do
    skip "Set READOUT_CLICKHOUSE_TEST=1 with the ClickHouse test schema" unless ENV["READOUT_CLICKHOUSE_TEST"] == "1"

    Clickhouse.new.insert([
      histogram("baseline", "/publish", 200, 80, [ 80, 0, 0 ]),
      histogram("canary", "/publish", 200, 30, [ 0, 30, 0 ]),
      histogram("canary", "/publish", 500, 8, [ 0, 8, 0 ]),
      histogram("canary", "/publish", 429, 7, [ 0, 7, 0 ]),
      histogram("canary", "/small", 500, 3, [ 0, 3, 0 ]),
      histogram("baseline", "/small", 200, 4, [ 4, 0, 0 ]),
      exception("Returning", "old", 2.days.ago), exception("Returning", "canary", 4.minutes.ago),
      exception("New", "canary", 5.minutes.ago), exception("Existing", "canary", 6.minutes.ago),
      exception("Existing", "baseline", 6.minutes.ago)
    ])

    sign_in
    get "/api/projects/#{@project.id}/regressions", params: comparison
    assert_response :success
    report = response.parsed_body
    assert_equal 1, report.fetch("comparable_routes")
    assert_equal 1, report.fetch("skipped_routes")
    route = report.fetch("routes").sole
    assert_equal "/publish", route.fetch("route")
    assert_equal %w[errors latency throttling], route.fetch("findings")
    assert_equal 45, route.fetch("candidate").fetch("requests")
    assert_equal 80, route.fetch("baseline").fetch("requests")
    assert_equal 8, route.fetch("extra_errors")
    assert_equal [ "New", "Returning" ], report.fetch("errors").pluck("type")
    assert_equal [ false, true ], report.fetch("errors").pluck("seen_before")
    assert report.fetch("errors").all? { |error| error.fetch("sample_trace_id").present? }
  end

  private

  def comparison
    { environment: "production", service: "store", version: "canary", compare: "baseline" }
  end

  def histogram(version, route, status, count, buckets)
    { project_id: @project.id, environment: "production", signal: "metrics", occurred_at: date(5.minutes.ago), service: "store",
      route: route, version: version, status: status, name: "http.server.request.duration", metric_count: count,
      metric_bounds: [ 0.1, 0.4 ], metric_buckets: buckets, attributes: { "unit" => "s", "readout.temporality" => "1" }.to_json }
  end

  def exception(type, version, at)
    { project_id: @project.id, environment: "production", signal: "exception", occurred_at: date(at), service: "store",
      version: version, trace_id: SecureRandom.hex(16),
      attributes: { "exception.type" => type, "readout.exception.frame" => "app/jobs/publish.rb" }.to_json }
  end

  def date(at)
    at.utc.strftime("%Y-%m-%d %H:%M:%S.%L")
  end
end
