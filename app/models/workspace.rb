class Workspace < ApplicationRecord
  has_many :memberships
  has_many :projects
  validates :name, presence: true, length: { maximum: 100 }
end
