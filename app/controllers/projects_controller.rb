class ProjectsController < ApplicationController
  before_action :require_user
  before_action :require_project, except: %i[current_session create]
  before_action :require_workspace_admin, only: %i[access update_access update_grant]
  before_action :require_editor, only: %i[keys create_key revoke_key]

  def current_session
    memberships = current_user.memberships.includes(:workspace).order(:id)
    projects = Project.accessible_to(current_user).order(:name).group_by(&:workspace_id)
    grants = ProjectGrant.where(membership_id: memberships.select(:id)).pluck(:project_id, :role).to_h
    render json: {
      user: current_user.slice(:name),
      workspaces: memberships.map do |membership|
        workspace = membership.workspace
        { id: workspace.id, name: workspace.name, role: membership.role,
          projects: projects.fetch(workspace.id, []).map do |project|
            present(project, project.access_role(membership, grants[project.id]))
          end }
      end
    }
  end

  def access
    grants = @project.project_grants.pluck(:membership_id, :role).to_h
    memberships = @project.workspace.memberships.includes(:user).order(:id)
    render json: { restricted: @project.restricted, members: memberships.map { |member|
      { id: member.user_id, name: member.user.name, role: member.role, grant: grants[member.id] }
    } }
  end

  def update_access
    restricted = payload["restricted"]
    raise ArgumentError, "Choose a project visibility policy" unless [ true, false ].include?(restricted)

    @project.with_lock do
      if @project.restricted != restricted
        @project.update!(restricted: restricted)
        audit!("project.access_changed", restricted ? "restricted" : "workspace")
      end
    end
    access
  end

  def update_grant
    role = payload["role"]
    raise ArgumentError, "Choose a project role" unless [ nil, "viewer", "editor" ].include?(role)

    membership = @project.workspace.memberships.find_by!(user_id: params[:user_id])
    raise ArgumentError, "Workspace administrators retain access to all projects" if membership.role == "admin"

    @project.with_lock do
      grant = @project.project_grants.find_or_initialize_by(membership: membership)
      if role && grant.role != role
        grant.update!(role: role)
        audit!("project.grant_changed", "#{membership.user_id}:#{role}")
      elsif role.nil? && grant.persisted?
        grant.destroy!
        audit!("project.grant_revoked", membership.user_id)
      end
    end
    access
  end

  def create
    membership = current_user.memberships.find_by!(workspace_id: params[:workspace_id])
    return render json: { error: "Workspace admin access required" }, status: :forbidden unless membership.role == "admin"

    Project.transaction do
      @project = membership.workspace.projects.create!(name: payload["name"], repository_url: payload["repository_url"].presence)
      audit!("project.created", @project.id)
    end
    render json: present(@project, membership.role), status: :created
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

  private

  def present(project, role)
    project.slice(:id, :name, :repository_url, :restricted).merge(role: role)
  end

  def require_workspace_admin
    return if @membership.role == "admin"

    render json: { error: "Workspace admin access required" }, status: :forbidden
  end
end
