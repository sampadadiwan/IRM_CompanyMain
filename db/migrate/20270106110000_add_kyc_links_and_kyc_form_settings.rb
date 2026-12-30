# 1. The KYC of a deal investor and of a sale's interest, as commitments and expressions of interest already have.
# 2. Which KYC form a fund, opportunity, deal or sale takes, one per KYC type. Blank: any form, as before.
# Every record already there stays blank. Nothing to backfill.
class AddKycLinksAndKycFormSettings < ActiveRecord::Migration[8.1]
  SETTINGS = %i[individual_kyc_form_type non_individual_kyc_form_type].freeze

  def change
    %i[deal_investors interests].each do |table|
      add_reference table, :investor_kyc, foreign_key: true, null: true
    end

    %i[funds investment_opportunities deals secondary_sales].each do |table|
      SETTINGS.each do |setting|
        # MySQL allows 64 characters for an index name; the opportunities' default one is longer
        index = table == :investment_opportunities && setting == :non_individual_kyc_form_type ? { name: "index_io_on_non_individual_kyc_form_type_id" } : true
        add_reference table, setting, foreign_key: { to_table: :form_types }, null: true, index:
      end
    end
  end
end
