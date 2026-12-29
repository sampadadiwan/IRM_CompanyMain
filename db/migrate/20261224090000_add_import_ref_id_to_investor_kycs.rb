# The Import Ref column of the onboarding import: the uploader's own reference for a row, kept on the KYC the row
# creates (every row creates exactly one). A later row with the same ref in the same company is skipped as a duplicate
# (InvestorOnboarding#skip_reason_for_row). Empty for KYCs made any other way.
#
# The index is not unique: a deleted KYC keeps its row (soft delete), and its ref must be free to use again.
class AddImportRefIdToInvestorKycs < ActiveRecord::Migration[8.1]
  def change
    # One ALTER for the column and its index
    change_table :investor_kycs, bulk: true do |t|
      t.string :import_ref_id, limit: 100
      t.index %i[entity_id import_ref_id]
    end
  end
end
