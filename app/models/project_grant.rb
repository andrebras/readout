class ProjectGrant < ApplicationRecord
  belongs_to :project
  belongs_to :membership

  validates :role, inclusion: { in: %w[viewer editor] }
  validate :membership_in_project_workspace

  private

  # A grant may only name a member of the project's own workspace.
  def membership_in_project_workspace
    return unless project && membership
    errors.add(:membership, "must belong to the project's workspace") if membership.workspace_id != project.workspace_id
  end
end
