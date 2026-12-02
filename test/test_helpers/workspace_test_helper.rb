# Every test starts with one workspace, one project with an ingestion key, and an editor in that
# workspace, plus a second project with the same name in another workspace to check isolation.
module WorkspaceTestHelper
  extend ActiveSupport::Concern

  included do
    setup do
      @issuer = "https://issuer.example"
      @previous_issuer = ENV["OIDC_ISSUER"]
      ENV["OIDC_ISSUER"] = @issuer
      @workspace = Workspace.create!(name: "Store operators")
      @project = @workspace.projects.create!(name: "Store")
      @user = User.create!(subject: "#{@issuer}|operator", name: "Operator")
      @workspace.memberships.create!(user: @user, role: "editor")
      @other = Workspace.create!(name: "Another company").projects.create!(name: "Store")
      @token = "ro_#{SecureRandom.urlsafe_base64(32)}"
      @key = @project.ingest_keys.create!(name: "Collector", environment: "production", digest: IngestKey.digest_for(@token))
    end

    teardown do
      ENV["OIDC_ISSUER"] = @previous_issuer
    end
  end
end
