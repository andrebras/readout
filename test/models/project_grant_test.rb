require "test_helper"

class ProjectGrantTest < ActiveSupport::TestCase
  setup do
    @membership = @workspace.memberships.find_by!(user: @user)
  end

  test "a grant can name a member of the project's workspace" do
    restricted = @workspace.projects.create!(name: "Payments", restricted: true)

    assert ProjectGrant.new(project: restricted, membership: @membership, role: "viewer").valid?
  end

  test "a grant cannot name a member of another workspace" do
    @other.update!(restricted: true)
    grant = ProjectGrant.new(project: @other, membership: @membership, role: "viewer")

    assert_not grant.valid?
    assert_includes grant.errors[:membership], "must belong to the project's workspace"
  end
end
