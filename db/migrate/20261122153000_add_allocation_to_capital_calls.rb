# Excluded investors in a capital call (openspec/changes/capital-call-excluded-investors, design D3–D5, D10):
# - capital_calls.excluded_commitment_ids: commitments left out of this call (set on create only)
# - capital_calls.cover_shortfall: "Other investors make up any shortfall"
# - capital_calls.cap_at_undrawn: false for every call that exists today, so recomputing one never changes it;
#   set true on create (D4)
# - capital_calls.allocation_summary / capital_remittances.allocation_breakdown: the stored working (D10)
# All nullable or defaulted adds, so MySQL 8 applies them instantly; capital_remittances is large.
class AddAllocationToCapitalCalls < ActiveRecord::Migration[8.1]
  def change
    change_table :capital_calls, bulk: true do |t|
      t.json :excluded_commitment_ids
      # NULL until create fills it from the call basis (CapitalCall#default_cover_shortfall)
      t.boolean :cover_shortfall # rubocop:disable Rails/ThreeStateBooleanColumn
      t.boolean :cap_at_undrawn, null: false, default: false
      t.json :allocation_summary
    end
    add_column :capital_remittances, :allocation_breakdown, :json
  end
end
