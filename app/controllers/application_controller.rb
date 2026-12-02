class ApplicationController < ActionController::Base
  protect_from_forgery with: :exception
  before_action { response.headers["Cache-Control"] = "no-store" }

  rescue_from ActiveRecord::RecordNotFound, with: -> { render json: { error: "Not found" }, status: :not_found }
  rescue_from ActiveRecord::RecordInvalid do |error|
    render json: { error: error.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
  end
  rescue_from ArgumentError do |error|
    render json: { error: error.message }, status: :unprocessable_entity
  end
  rescue_from Clickhouse::Unavailable do
    render json: { error: "Telemetry storage is temporarily unavailable" }, status: :service_unavailable
  end

  private

  def current_user
    @current_user ||= User.find_by(id: session[:user_id])
  end

  def require_user
    return if current_user

    render json: { error: "Sign in to continue" }, status: :unauthorized
  end

  def require_project
    @project = Project.accessible_to(current_user).find(params[:project_id])
    @membership = current_user.memberships.find_by!(workspace_id: @project.workspace_id)
    @project_role = @project.access_role(@membership, @project.project_grants.find_by(membership: @membership)&.role)
    raise ActiveRecord::RecordNotFound unless @project_role
  end

  def require_editor
    return if %w[editor admin].include?(@project_role)

    render json: { error: "Project editor access required" }, status: :forbidden
  end

  def payload
    request.request_parameters
  end

  def audit!(action, target)
    @project.audit_events.create!(user: current_user, action: action, target: target.to_s)
  end
end
