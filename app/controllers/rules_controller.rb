class RulesController < ApplicationController
  before_action :require_user
  before_action :require_project
  before_action :require_editor, only: %i[create update]

  def index
    render json: { rules: @project.alert_rules.order(id: :desc).limit(100).map { |rule| present(rule) },
      destinations: destinations.keys.sort }
  end

  def preview
    definition = RuleEvaluation.normalize(payload["definition"])
    at = payload["to"].present? ? Time.iso8601(payload["to"]) : Time.current
    render json: { windows: RuleEvaluation.build(@project, definition).preview(at: at) }
  end

  def create
    rule = AlertRule.transaction do
      record = @project.alert_rules.create!(user: current_user, name: payload["name"], definition: definition_for_save(payload["definition"]))
      audit!("alert_rule.created", record.id)
      record
    end
    render json: present(rule), status: :created
  end

  def update
    changes = payload
    rule = @project.alert_rules.find(params[:id])
    if changes.key?("enabled") && ![ true, false ].include?(changes["enabled"])
      raise ArgumentError, "Choose whether the rule is enabled"
    end

    rule.with_lock do
      attributes = changes.slice("enabled", "name")
      attributes["definition"] = definition_for_save(changes["definition"]) if changes.key?("definition")
      rule.assign_attributes(attributes)
      if rule.enabled_changed? || rule.definition_changed?
        rule.alert_states.delete_all
        rule.alert_transitions.where(delivered_at: nil, cancelled_at: nil).update_all(cancelled_at: Time.current)
        rule.assign_attributes(status: rule.enabled ? "pending" : "disabled", evaluated_at: nil)
      end
      if rule.changed?
        rule.save!
        audit!("alert_rule.updated", rule.id)
      end
    end
    render json: present(rule)
  end

  private

  def destinations
    @destinations ||= SlackDestinations.new.for_project(@project.id)
  end

  def definition_for_save(input)
    definition = RuleEvaluation.normalize(input)
    destination = input["destination"]
    if destination.present? && !destinations.key?(destination)
      raise ArgumentError, "Choose an available Slack destination"
    end

    definition.merge("destination" => destination.presence)
  end

  def present(rule)
    rule.slice(:id, :name, :definition, :enabled, :status, :evaluated_at)
  end
end
