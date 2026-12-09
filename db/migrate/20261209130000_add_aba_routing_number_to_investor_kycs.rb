# frozen_string_literal: true

# kyc-aba-routing-number — the LP's 9-digit US ABA routing number, its own KYC column (US deployments only; the
# India screens never show it). Read by NACHA payout files as a routing source and guarded like the account number.
class AddAbaRoutingNumberToInvestorKycs < ActiveRecord::Migration[8.1]
  def change
    # 9 digits once spaces and dashes are dropped (AbaRouting.normalize); nullable — most KYCs (India) never have one
    add_column :investor_kycs, :aba_routing_number, :string, limit: 9
  end
end
