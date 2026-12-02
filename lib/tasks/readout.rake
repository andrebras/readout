namespace :readout do
  desc "Evaluate alert rules and deliver pending notifications"
  task tick: :environment do
    RuleRunner.new.run
    SlackDelivery.new.run
  end

  desc "Create a workspace and grant a member access using an exact OIDC subject"
  task grant: :environment do
    workspace_name = ENV.fetch("WORKSPACE")
    subject = "#{ENV.fetch('OIDC_ISSUER')}|#{ENV.fetch('OIDC_SUBJECT')}"
    role = ENV.fetch("ROLE", "admin")
    workspace = Workspace.find_or_create_by!(name: workspace_name)
    user = User.find_or_create_by!(subject: subject) { |record| record.name = "Readout user" }
    workspace.memberships.find_or_initialize_by(user: user).update!(role: role)
  end

  desc "Revoke a member's workspace access and remove their project grants"
  task revoke: :environment do
    workspace = Workspace.find_by!(name: ENV.fetch("WORKSPACE"))
    subject = "#{ENV.fetch('OIDC_ISSUER')}|#{ENV.fetch('OIDC_SUBJECT')}"
    user = User.find_by!(subject: subject)
    workspace.memberships.find_by!(user: user).destroy!
  end
end
