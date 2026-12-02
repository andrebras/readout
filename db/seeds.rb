return unless Rails.env.development? && ENV["READOUT_DEMO"] == "1"

workspace = Workspace.find_or_create_by!(name: "Demo workspace")
user = User.find_or_create_by!(subject: "local-demo") { |record| record.name = "Demo operator" }
workspace.memberships.find_or_create_by!(user: user) { |record| record.role = "admin" }
project = workspace.projects.find_or_create_by!(name: "Rails storefront")
if ENV["READOUT_DEMO_INGEST_TOKEN"].present?
  project.ingest_keys.find_or_create_by!(digest: IngestKey.digest_for(ENV.fetch("READOUT_DEMO_INGEST_TOKEN"))) do |key|
    key.name = "Local demo collector"
    key.environment = "production"
  end
end
