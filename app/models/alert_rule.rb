class AlertRule < ApplicationRecord
  belongs_to :project
  belongs_to :user
  has_many :alert_states, dependent: :delete_all
  has_many :alert_transitions
  validates :name, presence: true, length: { maximum: 100 }
end
