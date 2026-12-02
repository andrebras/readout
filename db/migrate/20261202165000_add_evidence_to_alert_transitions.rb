class AddEvidenceToAlertTransitions < ActiveRecord::Migration[8.1]
  def change
    add_column :alert_transitions, :evidence, :jsonb
  end
end
