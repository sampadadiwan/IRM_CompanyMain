# EV-G1: store how the gate filled each redemption, at Confirm.
# NULL, no default, end of table, no index: INSTANT on MySQL 8.4. Subscriptions stay NULL.
class AddGateWorkingToDealingFills < ActiveRecord::Migration[8.1]
  def change
    add_column :dealing_fills, :gate_working, :json
  end
end
