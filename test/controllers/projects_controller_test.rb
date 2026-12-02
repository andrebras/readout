require "test_helper"

class ProjectsControllerTest < ActionDispatch::IntegrationTest
  test "an editor creates an ingestion key whose token is shown once and stored only as a digest" do
    sign_in
    post "/api/projects/#{@project.id}/ingest_keys", params: { name: "Edge collector", environment: "staging" }, as: :json
    assert_response :created
    token = response.parsed_body.fetch("token")
    key = @project.ingest_keys.find(response.parsed_body.fetch("id"))
    assert_equal IngestKey.digest_for(token), key.digest
    assert_equal "staging", key.environment
    assert_equal [ "ingest_key.created" ], @project.audit_events.pluck(:action)

    get "/api/projects/#{@project.id}/ingest_keys"
    assert_response :success
    listed = response.parsed_body.fetch("keys")
    assert_equal [ key.id, @key.id ], listed.pluck("id")
    assert_not_includes response.body, token
    assert_not_includes response.body, key.digest
  end

  test "a revoked key leaves the list and can no longer ingest" do
    sign_in
    delete "/api/projects/#{@project.id}/ingest_keys/#{@key.id}"
    assert_response :no_content
    assert @key.reload.revoked_at
    get "/api/projects/#{@project.id}/ingest_keys"
    assert_empty response.parsed_body.fetch("keys")

    post "/v1/logs", params: log_payload.to_json, headers: { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    assert_response :unauthorized
  end

  test "keys of another project cannot be revoked through this project" do
    foreign = @other.ingest_keys.create!(name: "Other", environment: "production", digest: IngestKey.digest_for("ro_#{'x' * 40}"))
    @other.workspace.memberships.create!(user: @user, role: "editor")
    sign_in
    delete "/api/projects/#{@project.id}/ingest_keys/#{foreign.id}"
    assert_response :not_found
    assert_nil foreign.reload.revoked_at
  end

  test "a viewer cannot list or revoke ingestion keys" do
    @workspace.memberships.find_by!(user: @user).update!(role: "viewer")
    sign_in
    get "/api/projects/#{@project.id}/ingest_keys"
    assert_response :forbidden
    delete "/api/projects/#{@project.id}/ingest_keys/#{@key.id}"
    assert_response :forbidden
    assert_nil @key.reload.revoked_at
  end

  test "only a workspace admin creates projects, and only in their own workspace" do
    sign_in
    post "/api/workspaces/#{@workspace.id}/projects", params: { name: "Checkout" }, as: :json
    assert_response :forbidden

    @workspace.memberships.find_by!(user: @user).update!(role: "admin")
    post "/api/workspaces/#{@other.workspace_id}/projects", params: { name: "Checkout" }, as: :json
    assert_response :not_found
    post "/api/workspaces/#{@workspace.id}/projects", params: { name: "Checkout" }, as: :json
    assert_response :created
    assert_equal "admin", response.parsed_body.fetch("role")
    assert_equal [ "Checkout", "Store" ], @workspace.projects.order(:name).pluck(:name)
  end

  test "workspace administrators cannot be given a project grant" do
    @workspace.memberships.find_by!(user: @user).update!(role: "admin")
    sign_in
    put "/api/projects/#{@project.id}/access/#{@user.id}", params: { role: "viewer" }, as: :json
    assert_response :unprocessable_entity
    assert_empty @project.project_grants
  end
end
