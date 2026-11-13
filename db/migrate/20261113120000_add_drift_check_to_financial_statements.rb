# "Changed since locked" is worked out by a background job (FinancialStatementDriftJob) and stored here, so screens
# only read it: drift_lines = the accounts whose current figure differs from the frozen one ([] = unchanged),
# drift_checked_at = when the job last compared them (nil = not checked yet)
class AddDriftCheckToFinancialStatements < ActiveRecord::Migration[8.1]
  def change
    change_table :financial_statements, bulk: true do |t|
      t.json :drift_lines
      t.datetime :drift_checked_at
    end
  end
end
