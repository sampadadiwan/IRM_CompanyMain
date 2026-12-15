# D-G1: store each generated payment's share working (support_assistant_engine_fixes.md).
# Large table. One add_column at the end of the table, no index: INSTANT on MySQL 8.4.
# NULL, no default: the working was never recorded for old rows, so nothing is backfilled.
class AddAllocationBreakdownToCapitalDistributionPayments < ActiveRecord::Migration[8.1]
  def change
    add_column :capital_distribution_payments, :allocation_breakdown, :json
  end
end
