class AddProjectGrants < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :restricted, :boolean, null: false, default: false
    create_table :project_grants do |table|
      table.references :project, null: false, foreign_key: true
      table.references :membership, null: false, foreign_key: { on_delete: :cascade }
      table.string :role, null: false
      table.index %i[project_id membership_id], unique: true
      table.check_constraint "role IN ('viewer', 'editor')", name: "project_grant_role"
    end
  end
end
