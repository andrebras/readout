class IngestKey < ApplicationRecord
  belongs_to :project
  validates :name, presence: true, length: { maximum: 100 }
  validates :environment, format: { with: /\A[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}\z/ }

  def self.digest_for(token)
    Digest::SHA256.hexdigest(token)
  end

  def self.authenticate(header)
    token = header.to_s[/\ABearer (ro_[A-Za-z0-9_-]{32,100})\z/, 1]
    find_by(digest: digest_for(token), revoked_at: nil) if token
  end
end
