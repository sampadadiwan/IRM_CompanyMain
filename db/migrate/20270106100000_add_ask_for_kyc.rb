# "Ask for KYC" on an opportunity, a deal and a secondary sale: whether onboarding an investor there creates a blank KYC.
# Off for every record already there. Nothing to backfill.
class AddAskForKyc < ActiveRecord::Migration[8.1]
  def change
    add_column :investment_opportunities, :ask_for_kyc, :boolean, default: false, null: false
    add_column :deals, :ask_for_kyc, :boolean, default: false, null: false
    add_column :secondary_sales, :ask_for_kyc, :boolean, default: false, null: false
  end
end
