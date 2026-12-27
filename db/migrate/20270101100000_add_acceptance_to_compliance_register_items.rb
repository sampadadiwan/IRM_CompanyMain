# What an approver accepted, and until when — openspec/changes/compliance-trust-and-daily-use/lld.md › Schema Detail.
# approved_result_id has no foreign key, like first_result_id and last_result_id beside it.
class AddAcceptanceToComplianceRegisterItems < ActiveRecord::Migration[8.1]
  def change
    change_table :compliance_register_items, bulk: true do |t|
      # The result whose failing names were accepted: a name not in it reopens the item (H1)
      t.bigint :approved_result_id
      # When to look again (H3); blank for breaches accepted before this change (E10)
      t.date :review_on
      # new_name, worse or review_due
      t.string :reopened_reason, limit: 12
      # The 08:00 job finds the reviews that are due
      t.index %i[status review_on], name: "idx_creg_review"
    end
  end
end
