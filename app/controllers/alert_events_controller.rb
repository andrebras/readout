class AlertEventsController < ApplicationController
  before_action :require_user
  before_action :require_project

  def index
    render json: { events: events.order(id: :desc).limit(50).map { |event| present(event) } }
  end

  def show
    event = events.find(params[:id])
    evidence = event.evidence
    ids = evidence&.fetch("sample_ids") || []
    samples = evidence ? AlertEvidenceQuery.new(@project, {}).records(ids, evidence.fetch("window")) : []
    render json: detail(event, ids, samples)
  rescue Clickhouse::Unavailable
    render json: detail(event, ids, [], telemetry_unavailable: true)
  end

  private

  def events
    AlertTransition.joins(:alert_rule).where(alert_rules: { project_id: @project.id }).includes(:alert_rule)
  end

  def detail(event, ids, samples, telemetry_unavailable: false)
    { event: present(event), evidence: event.evidence&.except("sample_ids"), expected_samples: ids.size,
      samples: samples, telemetry_unavailable: telemetry_unavailable }
  end

  def present(event)
    event.slice(:id, :group_name, :status, :value, :created_at, :delivered_at, :cancelled_at, :attempts)
      .merge(rule_name: event.evidence&.fetch("rule_name") || event.alert_rule.name)
  end
end
