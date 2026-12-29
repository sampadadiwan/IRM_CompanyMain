# ② Records each investor's sale with the country and US state they were in at that time. Safe to repeat.
# Worked examples H4, E7, E8, E24 — openspec/changes/us-spv-filings/business-rules.md
class SpvSales
  class << self
    # The current sales, recorded or brought up to date
    def call(fund, first_sale_date)
      signed = signature_days(fund)
      stored = SpvSale.where(fund_id: fund.id).index_by(&:capital_commitment_id)
      fresh = []
      commitment_ids = commitment_rows(fund).map do |id, commitment_date, *kyc_place|
        # A sale is never dated before the first one
        sold_on = [signed[id] || commitment_date, first_sale_date].compact.max
        place = location(*kyc_place)
        stored[id] ? refresh(stored[id], sold_on, place) : fresh << new_row(fund, id, sold_on, place)
        id
      end
      # The unique key on the commitment makes a second, simultaneous run harmless
      SpvSale.insert_all(fresh) if fresh.any?
      SpvSale.where(fund_id: fund.id, capital_commitment_id: commitment_ids).to_a
    end

    private

    # Only what is needed, in one query: the commitment's day and its KYC's place. A removed commitment is not listed (E9)
    def commitment_rows(fund)
      fund.capital_commitments.unscope(:order).left_joins(:investor_kyc)
          .pluck("capital_commitments.id", "capital_commitments.commitment_date", "investor_kycs.country_code", "investor_kycs.us_state_code")
    end

    # The only reader of the residency columns that investor onboarding fills
    def location(country, state)
      country = country.presence&.upcase
      # A state means something only inside the US
      { country_code: country, us_state_code: (state.presence&.upcase if country == "US") }
    end

    def signature_days(fund)
      Document.where(owner_type: "CapitalCommitment", owner_id: fund.capital_commitments.select(:id), owner_tag: "Signed")
              .where(from_template_id: Document.where(esign_status: "completed", entity_id: fund.entity_id).select(:id))
              .group(:owner_id).minimum(:created_at).transform_values { |time| UsBusinessDay.day_of(time) }
    end

    def refresh(sale, sold_on, place)
      sale.sold_on = sold_on
      # E24 — a known place is kept; a missing one is filled when the KYC is completed (E8)
      sale.assign_attributes(place) unless sale.placed?
      sale.save! if sale.changed?
    end

    def new_row(fund, commitment_id, sold_on, place)
      { entity_id: fund.entity_id, fund_id: fund.id, capital_commitment_id: commitment_id, sold_on:, **place }
    end
  end
end
