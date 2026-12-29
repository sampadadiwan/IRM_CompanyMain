# ① Runs when the last signer of a US SPV commitment document signs, so the first sale date is proposed that day and not
# only by the nightly run. Safe to repeat, like the sync itself.
# Worked example H1 — openspec/changes/us-spv-filings/business-rules.md
class SpvFirstSaleJob < ApplicationJob
  queue_as :low

  def perform(fund_id)
    # The SPV may have been undone since; the sync itself skips firms without the feature
    fund = Fund.find_by(id: fund_id)
    SpvFilingSync.call(fund) if fund
  end
end
