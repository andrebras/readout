class Project < ApplicationRecord
  belongs_to :workspace
  has_many :ingest_keys
  has_many :alert_rules
  has_many :audit_events
  has_many :project_grants
  scope :accessible_to, ->(user) {
    memberships = user.memberships
    projects = arel_table
    admin_workspaces = memberships.where(role: "admin").select(:workspace_id)
    granted_projects = ProjectGrant.where(membership_id: memberships.select(:id)).select(:project_id)
    where(workspace_id: memberships.select(:workspace_id)).where(
      projects[:restricted].eq(false).or(projects[:workspace_id].in(admin_workspaces.arel))
        .or(projects[:id].in(granted_projects.arel))
    )
  }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :workspace_id }
  validates :repository_url, format: { with: %r{\Ahttps://github\.com/[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+\z} }, allow_blank: true

  def access_role(membership, grant_role)
    !restricted? || membership.role == "admin" ? membership.role : grant_role
  end
end
