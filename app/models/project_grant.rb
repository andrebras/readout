class ProjectGrant < ApplicationRecord
  belongs_to :project
  belongs_to :membership

  validates :role, inclusion: { in: %w[viewer editor] }
end
