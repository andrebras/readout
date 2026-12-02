class ProjectsController < ApplicationController
  before_action :require_user
  before_action :require_project, only: %i[keys create_key revoke_key]
  before_action :require_editor, only: %i[keys create_key revoke_key]

  def current_session
    memberships = current_user.memberships.includes(workspace: :projects).order(:id)
    render json: {
      user: current_user.slice(:name),
      workspaces: memberships.map do |membership|
        workspace = membership.workspace
        { id: workspace.id, name: workspace.name, role: membership.role,
          projects: workspace.projects.sort_by(&:name).map { |project| project.slice(:id, :name, :repository_url) } }
      end
    }
  end

  def create
    membership = current_user.memberships.find_by!(workspace_id: params[:workspace_id])
    return render json: { error: "Workspace admin access required" }, status: :forbidden unless membership.role == "admin"

    Project.transaction do
      @project = membership.workspace.projects.create!(name: payload["name"], repository_url: payload["repository_url"].presence)
      audit!("project.created", @project.id)
    end
    render json: @project.slice(:id, :name, :repository_url), status: :created
  end

  def keys
    keys = @project.ingest_keys.where(revoked_at: nil).order(id: :desc).limit(100)
    render json: { keys: keys.map { |key| key.slice(:id, :name, :environment, :created_at) } }
  end

  def create_key
    token = "ro_#{SecureRandom.urlsafe_base64(32)}"
    key = IngestKey.transaction do
      record = @project.ingest_keys.create!(name: payload["name"], environment: payload["environment"], digest: IngestKey.digest_for(token))
      audit!("ingest_key.created", record.id)
      record
    end
    render json: key.slice(:id, :name, :environment).merge(token: token), status: :created
  end

  def revoke_key
    IngestKey.transaction do
      key = @project.ingest_keys.find(params[:id])
      key.update!(revoked_at: Time.current)
      audit!("ingest_key.revoked", key.id)
    end
    head :no_content
  end
end
