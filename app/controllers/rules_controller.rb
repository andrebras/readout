class RulesController < ApplicationController
  before_action :require_user
  before_action :require_project
  before_action :require_editor, only: %i[create update]

  def index
    render json: { rules: @project.alert_rules.order(id: :desc).limit(100).map { |rule| present(rule) } }
  end

  def preview
    definition = LogRule.normalize(payload["definition"])
    at = payload["to"].present? ? Time.iso8601(payload["to"]) : Time.current
    render json: { windows: LogRule.new(@project, definition).preview(at: at) }
  end

  def create
    rule = AlertRule.transaction do
      record = @project.alert_rules.create!(user: current_user, name: payload["name"], definition: LogRule.normalize(payload["definition"]))
      audit!("alert_rule.created", record.id)
      record
    end
    render json: present(rule), status: :created
  end

  def update
    raise ArgumentError, "Choose whether the rule is enabled" unless [true, false].include?(payload["enabled"])

    rule = @project.alert_rules.find(params[:id])
    rule.with_lock do
      enabled = payload["enabled"]
      if enabled != rule.enabled
        rule.alert_states.delete_all
        rule.update!(enabled: enabled, status: enabled ? "pending" : "disabled", evaluated_at: nil)
        audit!(enabled ? "alert_rule.enabled" : "alert_rule.disabled", rule.id)
      end
    end
    render json: present(rule)
  end

  private

  def present(rule)
    rule.slice(:id, :name, :definition, :enabled, :status, :evaluated_at)
  end
end
