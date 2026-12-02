class StoreFractionalAlertValues < ActiveRecord::Migration[8.0]
  def up
    change_column :alert_states, :value, :float, null: false
    change_column :alert_transitions, :value, :float, null: false
  end

  def down
    change_column :alert_states, :value, :integer, null: false
    change_column :alert_transitions, :value, :integer, null: false
  end
end
