class Membership < ApplicationRecord
  belongs_to :workspace
  belongs_to :user
  validates :role, inclusion: { in: %w[viewer editor admin] }
end
