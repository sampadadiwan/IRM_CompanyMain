# One investor's sale in a US SPV, with the country and US state they were in at that time. Once known, the place is
# never rewritten: a later move does not change which state is owed a notice (E24).
class SpvSale < ApplicationRecord
  belongs_to :entity
  belongs_to :fund
  belongs_to :capital_commitment
  attr_readonly :entity_id, :fund_id, :capital_commitment_id

  # A removed commitment's sale is kept but no longer counts (E9)
  scope :current, -> { where(capital_commitment_id: CapitalCommitment.select(:id)) }
  # E8 — no country, or in the US with no state: no state notice can be worked out
  scope :unplaced, -> { where(country_code: nil).or(where(country_code: "US", us_state_code: nil)) }

  # { [fund id, "CA"] => investors there }, for "Triggered by" on a page of filings, in one query
  def self.placed_counts(fund_ids)
    joins(:capital_commitment).where(fund_id: fund_ids).group("spv_sales.fund_id", "spv_sales.us_state_code")
                              .distinct.count("capital_commitments.investor_id")
  end

  def placed?
    country_code.present? && (country_code != "US" || us_state_code.present?)
  end
end
