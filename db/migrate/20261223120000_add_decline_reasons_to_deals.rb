# frozen_string_literal: true

# Why an investor passed on a deal — openspec/changes/add-deal-investor-crm
class AddDeclineReasonsToDeals < ActiveRecord::Migration[8.1]
  def change
    change_table :deal_investors, bulk: true do |t|
      # One of the deal's decline_reasons, and an optional free comment
      t.string :decline_reason, limit: 100
      t.string :decline_comment, limit: 500
    end
    # The reasons this deal offers; blank uses DealInvestor::DECLINE_REASONS
    add_column :deals, :decline_reasons, :json
  end
end
