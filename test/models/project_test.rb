require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  setup do
    @membership = @workspace.memberships.find_by!(user: @user)
    @restricted = @workspace.projects.create!(name: "Payments", restricted: true)
  end

  test "members see the open projects of their own workspaces only" do
    assert_equal [ @project ], Project.accessible_to(@user).to_a
    assert_empty Project.accessible_to(User.create!(subject: "#{@issuer}|stranger", name: "Stranger"))
  end

  test "a restricted project needs a grant unless the member is a workspace admin" do
    grant = @restricted.project_grants.create!(membership: @membership, role: "viewer")
    assert_equal [ @project, @restricted ].sort_by(&:id), Project.accessible_to(@user).order(:id).to_a

    grant.destroy!
    assert_not_includes Project.accessible_to(@user), @restricted

    @membership.update!(role: "admin")
    assert_includes Project.accessible_to(@user), @restricted
  end

  test "a grant opens only its own project" do
    secret = @workspace.projects.create!(name: "Secret", restricted: true)
    @restricted.project_grants.create!(membership: @membership, role: "editor")

    assert_includes Project.accessible_to(@user), @restricted
    assert_not_includes Project.accessible_to(@user), secret
  end

  test "workspace admin rights do not reach restricted projects of other workspaces" do
    @membership.update!(role: "admin")
    @other.update!(restricted: true)
    @other.workspace.memberships.create!(user: @user, role: "viewer")

    assert_not_includes Project.accessible_to(@user), @other
  end

  test "a grant through a membership of another workspace does not open a restricted project" do
    @other.update!(restricted: true)
    @other.workspace.memberships.create!(user: @user, role: "viewer")
    ProjectGrant.new(project: @other, membership: @membership, role: "editor").save!(validate: false)

    assert_not_includes Project.accessible_to(@user), @other
  end

  test "the project role comes from the workspace unless the project is restricted" do
    assert_equal "editor", @project.access_role(@membership, nil)
    assert_equal "editor", @project.access_role(@membership, "viewer")
    assert_nil @restricted.access_role(@membership, nil)
    assert_equal "viewer", @restricted.access_role(@membership, "viewer")

    @membership.role = "admin"
    assert_equal "admin", @restricted.access_role(@membership, nil)
  end
end
