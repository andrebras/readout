class TelemetryController < ApplicationController
  before_action :require_user
  before_action :require_project

  def overview
    render json: query.overview(params[:compare])
  end

  def logs
    live = params[:live] == "1"
    telemetry = query
    result = { records: telemetry.logs(live: live), server_time: Time.current.iso8601(3) }
    result.merge!(telemetry.log_insights(params[:group])) unless live
    render json: result
  end

  def trace
    telemetry = query
    spans = telemetry.trace(params[:trace_id])
    render json: { spans: spans, deployment: telemetry.deployment_for(spans.first) }, status: spans.empty? ? :not_found : :ok
  end

  def issues
    render json: { issues: query.issues }
  end

  def uptime
    render json: { checks: query.uptime }
  end

  def connection
    now = Time.current
    render json: TelemetryQuery.new(@project, { "environment" => params[:environment], "from" => (now - 15.minutes).iso8601 }, now: now).connection
  end

  def regressions
    render json: ReleaseRegression.new(query, params[:compare]).report
  end

  def releases
    render json: { releases: query.releases }
  end

  private

  def query
    TelemetryQuery.new(@project, params)
  end
end
