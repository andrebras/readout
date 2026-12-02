class CreateReadout < ActiveRecord::Migration[8.0]
  def change
    create_table(:workspaces) { |table| table.string :name, null: false }
    create_table :users do |table|
      table.string :subject, null: false
      table.string :name, null: false
      table.index :subject, unique: true
    end
    create_table :memberships do |table|
      table.references :workspace, null: false, foreign_key: true
      table.references :user, null: false, foreign_key: true
      table.string :role, null: false
      table.index %i[workspace_id user_id], unique: true
      table.check_constraint "role IN ('viewer', 'editor', 'admin')", name: "membership_role"
    end
    create_table :projects do |table|
      table.references :workspace, null: false, foreign_key: true
      table.string :name, null: false
      table.string :repository_url
      table.index %i[workspace_id name], unique: true
    end
    create_table :ingest_keys do |table|
      table.references :project, null: false, foreign_key: true
      table.string :name, null: false
      table.string :environment, null: false
      table.string :digest, null: false
      table.datetime :revoked_at
      table.index :digest, unique: true
      table.timestamps
    end
    create_table :alert_rules do |table|
      table.references :project, null: false, foreign_key: true
      table.references :user, null: false, foreign_key: true
      table.string :name, null: false
      table.jsonb :definition, null: false
      table.boolean :enabled, null: false, default: true
      table.string :status, null: false, default: "pending"
      table.datetime :evaluated_at
      table.timestamps
    end
    create_table :alert_states do |table|
      table.references :alert_rule, null: false, foreign_key: true
      table.string :group_name, null: false
      table.string :status, null: false
      table.integer :value, null: false
      table.index %i[alert_rule_id group_name], unique: true
      table.timestamps
    end
    create_table :alert_transitions do |table|
      table.references :alert_rule, null: false, foreign_key: true
      table.string :group_name, null: false
      table.string :status, null: false
      table.integer :value, null: false
      table.datetime :delivered_at
      table.integer :attempts, null: false, default: 0
      table.timestamps
    end
    create_table :audit_events do |table|
      table.references :project, null: false, foreign_key: true
      table.references :user, null: false, foreign_key: true
      table.string :action, null: false
      table.string :target, null: false
      table.timestamps
    end
  end
end
