# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_02_165000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "alert_rules", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "user_id", null: false
    t.string "name", null: false
    t.jsonb "definition", null: false
    t.boolean "enabled", default: true, null: false
    t.string "status", default: "pending", null: false
    t.datetime "evaluated_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_alert_rules_on_project_id"
    t.index ["user_id"], name: "index_alert_rules_on_user_id"
  end

  create_table "alert_states", force: :cascade do |t|
    t.bigint "alert_rule_id", null: false
    t.string "group_name", null: false
    t.string "status", null: false
    t.float "value", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["alert_rule_id", "group_name"], name: "index_alert_states_on_alert_rule_id_and_group_name", unique: true
    t.index ["alert_rule_id"], name: "index_alert_states_on_alert_rule_id"
  end

  create_table "alert_transitions", force: :cascade do |t|
    t.bigint "alert_rule_id", null: false
    t.string "group_name", null: false
    t.string "status", null: false
    t.float "value", null: false
    t.datetime "delivered_at"
    t.integer "attempts", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "cancelled_at"
    t.jsonb "evidence"
    t.index ["alert_rule_id"], name: "index_alert_transitions_on_alert_rule_id"
  end

  create_table "audit_events", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "user_id", null: false
    t.string "action", null: false
    t.string "target", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id"], name: "index_audit_events_on_project_id"
    t.index ["user_id"], name: "index_audit_events_on_user_id"
  end

  create_table "ingest_keys", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.string "name", null: false
    t.string "environment", null: false
    t.string "digest", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["digest"], name: "index_ingest_keys_on_digest", unique: true
    t.index ["project_id"], name: "index_ingest_keys_on_project_id"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.bigint "user_id", null: false
    t.string "role", null: false
    t.index ["user_id"], name: "index_memberships_on_user_id"
    t.index ["workspace_id", "user_id"], name: "index_memberships_on_workspace_id_and_user_id", unique: true
    t.index ["workspace_id"], name: "index_memberships_on_workspace_id"
    t.check_constraint "role::text = ANY (ARRAY['viewer'::character varying::text, 'editor'::character varying::text, 'admin'::character varying::text])", name: "membership_role"
  end

  create_table "project_grants", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "membership_id", null: false
    t.string "role", null: false
    t.index ["membership_id"], name: "index_project_grants_on_membership_id"
    t.index ["project_id", "membership_id"], name: "index_project_grants_on_project_id_and_membership_id", unique: true
    t.index ["project_id"], name: "index_project_grants_on_project_id"
    t.check_constraint "role::text = ANY (ARRAY['viewer'::character varying::text, 'editor'::character varying::text])", name: "project_grant_role"
  end

  create_table "projects", force: :cascade do |t|
    t.bigint "workspace_id", null: false
    t.string "name", null: false
    t.string "repository_url"
    t.boolean "restricted", default: false, null: false
    t.index ["workspace_id", "name"], name: "index_projects_on_workspace_id_and_name", unique: true
    t.index ["workspace_id"], name: "index_projects_on_workspace_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "subject", null: false
    t.string "name", null: false
    t.index ["subject"], name: "index_users_on_subject", unique: true
  end

  create_table "workspaces", force: :cascade do |t|
    t.string "name", null: false
  end

  add_foreign_key "alert_rules", "projects"
  add_foreign_key "alert_rules", "users"
  add_foreign_key "alert_states", "alert_rules"
  add_foreign_key "alert_transitions", "alert_rules"
  add_foreign_key "audit_events", "projects"
  add_foreign_key "audit_events", "users"
  add_foreign_key "ingest_keys", "projects"
  add_foreign_key "memberships", "users"
  add_foreign_key "memberships", "workspaces"
  add_foreign_key "project_grants", "memberships", on_delete: :cascade
  add_foreign_key "project_grants", "projects"
  add_foreign_key "projects", "workspaces"
end
