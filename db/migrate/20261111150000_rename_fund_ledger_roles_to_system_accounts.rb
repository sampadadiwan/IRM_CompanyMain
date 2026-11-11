# Fund ledger (derived) — openspec/changes/fund-ledger-derived, design log "Roles renamed System accounts".
#
# The ledger's "roles" (which of the fund's accounts is the Bank, the Drawdown receivable, the TDS payable…) are
# renamed "system accounts": "role" means a user's permission (Approver, Company admin) everywhere else in the app.
#
#   fund_ledger_roles      → fund_ledger_system_accounts
#   role (column)          → kind            values unchanged: "bank", "tds_payable", …
#   indexes                → renamed to match
#   audits.auditable_type  'FundLedgerRole' → 'FundLedgerSystemAccount' (so existing audit rows still load)
#
# A rename, not a re-create: rows already in the table (the demo fund's) are kept. The audits UPDATE filters on
# auditable_type, the leading column of the auditable_index, so it never scans the audits table; production has no
# such rows (the feature wasn't deployed before this rename).
class RenameFundLedgerRolesToSystemAccounts < ActiveRecord::Migration[8.1]
  # [table, old index name, new index name] — renamed only when the old one exists, so the result is the same
  # whether or not Rails already renamed a default-named index with the table / column
  INDEXES = [
    %w[index_fund_ledger_system_accounts_on_entity_id index_fund_ledger_roles_on_entity_id],
    %w[idx_fl_system_accounts_on_account idx_fl_roles_on_account],
    %w[index_fund_ledger_system_accounts_on_fund_id_and_kind index_fund_ledger_roles_on_fund_id_and_role]
  ].freeze

  def up
    # 1. Table and column
    rename_table :fund_ledger_roles, :fund_ledger_system_accounts
    rename_column :fund_ledger_system_accounts, :role, :kind

    # 2. Index names to match (Rails renames only the default-named ones on its own, and may already have)
    INDEXES.each do |new_name, old_name|
      rename_index :fund_ledger_system_accounts, old_name, new_name if index_name_exists?(:fund_ledger_system_accounts, old_name)
    end
    # The (fund_id, role) index may have been renamed with the table but still carry the old column name
    if index_name_exists?(:fund_ledger_system_accounts, "index_fund_ledger_system_accounts_on_fund_id_and_role")
      rename_index :fund_ledger_system_accounts, "index_fund_ledger_system_accounts_on_fund_id_and_role",
                   "index_fund_ledger_system_accounts_on_fund_id_and_kind"
    end

    # 3. Audit rows of the renamed model, so the Audits tab can still load them
    execute "UPDATE audits SET auditable_type = 'FundLedgerSystemAccount' WHERE auditable_type = 'FundLedgerRole'"
  end

  def down
    # 3. Audit rows back to the old model name
    execute "UPDATE audits SET auditable_type = 'FundLedgerRole' WHERE auditable_type = 'FundLedgerSystemAccount'"

    # 2. Index names back (before the table rename, while the new names exist)
    INDEXES.each do |new_name, old_name|
      rename_index :fund_ledger_system_accounts, new_name, old_name if index_name_exists?(:fund_ledger_system_accounts, new_name)
    end

    # 1. Column and table
    rename_column :fund_ledger_system_accounts, :kind, :role
    rename_table :fund_ledger_system_accounts, :fund_ledger_roles
  end
end
