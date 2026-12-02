class Project < ApplicationRecord
  belongs_to :workspace
  has_many :ingest_keys
  has_many :alert_rules
  has_many :audit_events
  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :workspace_id }
  validates :repository_url, format: { with: %r{\Ahttps://github\.com/[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+\z} }, allow_blank: true
end
