class AllowAlertDeliveryCancellation < ActiveRecord::Migration[8.0]
  def change
    add_column :alert_transitions, :cancelled_at, :datetime
  end
end
