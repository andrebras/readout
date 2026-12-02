require "test_helper"

class ProjectAccessTest < ActionDispatch::IntegrationTest
  test "authorization isolates projects with identical names on every read path" do
    get "/api/projects/#{@project.id}/logs"
    assert_response :unauthorized
    sign_in
    %w[overview logs releases rules traces/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa].each do |endpoint|
      get "/api/projects/#{@other.id}/#{endpoint}"
      assert_response :not_found
    end
    post "/api/projects/#{@other.id}/rules/preview", params: { definition: {} }, as: :json
    assert_response :not_found
    get "/api/session"
    assert_response :success
    assert_equal [ @project.id ], response.parsed_body.fetch("workspaces").flat_map { |workspace| workspace.fetch("projects") }.pluck("id")
  end

  test "a viewer can read configuration and cannot create alerts or ingestion keys" do
    @workspace.memberships.find_by!(user: @user).update!(role: "viewer")
    sign_in
    get "/api/projects/#{@project.id}/rules"
    assert_response :success
    post "/api/projects/#{@project.id}/rules", params: { name: "Test", definition: {} }, as: :json
    assert_response :forbidden
    post "/api/projects/#{@project.id}/ingest_keys", params: { name: "Test", environment: "production" }, as: :json
    assert_response :forbidden
  end

  test "restricted projects use explicit viewer and editor grants" do
    @project.update!(restricted: true)
    membership = @workspace.memberships.find_by!(user: @user)
    sign_in
    get "/api/projects/#{@project.id}/rules"
    assert_response :not_found
    get "/api/session"
    assert_empty response.parsed_body.fetch("workspaces").first.fetch("projects")

    grant = @project.project_grants.create!(membership: membership, role: "viewer")
    get "/api/projects/#{@project.id}/rules"
    assert_response :success
    post "/api/projects/#{@project.id}/rules", params: { name: "Restricted", definition: {} }, as: :json
    assert_response :forbidden

    grant.update!(role: "editor")
    post "/api/projects/#{@project.id}/rules", params: { name: "Restricted", definition: {} }, as: :json
    assert_response :created
    get "/api/projects/#{@project.id}/access"
    assert_response :forbidden

    membership.destroy!
    assert_not ProjectGrant.exists?(grant.id)
    get "/api/projects/#{@project.id}/rules"
    assert_response :not_found
  end

  test "a workspace admin can grant restricted access only to workspace members" do
    @workspace.memberships.find_by!(user: @user).update!(role: "admin")
    member = User.create!(subject: "#{@issuer}|member", name: "Member")
    membership = @workspace.memberships.create!(user: member, role: "viewer")
    outsider = User.create!(subject: "#{@issuer}|outsider", name: "Outsider")
    sign_in

    patch "/api/projects/#{@project.id}/access", params: { restricted: true }, as: :json
    assert_response :success
    assert @project.reload.restricted
    put "/api/projects/#{@project.id}/access/#{outsider.id}", params: { role: "editor" }, as: :json
    assert_response :not_found
    put "/api/projects/#{@project.id}/access/#{member.id}", params: { role: "editor" }, as: :json
    assert_response :success
    assert_equal "editor", @project.project_grants.find_by!(membership: membership).role
    put "/api/projects/#{@project.id}/access/#{member.id}", params: { role: nil }, as: :json
    assert_response :success
    assert_empty @project.project_grants
  end
end
