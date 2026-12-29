# ⑥ Weekly: looks for Form Ds that counsel filed without anyone telling CapHive, and re-reads filed ones once a month.
# One at a time, slowly, and stops as soon as the SEC says it is too much.
# Worked examples H11, E22, X10 — openspec/changes/us-spv-filings/business-rules.md
class SpvFormDSweepJob < ApplicationJob
  queue_as :low

  # Under the SEC's 10 requests a second: two requests, then this pause
  PAUSE = 0.4
  # A day short of a week, so a run that starts a little earlier than the last still counts
  UNFILED_EVERY = 6.days
  FILED_EVERY = 30.days

  def perform
    due.find_each do |filing|
      SpvFormDVerification.call(filing)
      sleep(PAUSE)
    rescue SecEdgarClient::Throttled, SecEdgarClient::NotConfigured => e
      # Every further request would be refused as well; the next run continues
      ErrorReport.notify(e, job: self, message: "The SEC check stopped early")
      break
    rescue SecEdgarClient::Error => e
      Rails.logger.warn("[SpvFormDSweepJob] filing #{filing.id}: #{e.class} #{e.message}")
    rescue StandardError => e
      ErrorReport.notify(e, job: self, entity_id: filing.entity_id, message: "SEC check failed for filing #{filing.id}")
    end
  end

  private

  def due
    with_cik = SpvOffering.where.not(cik: nil).select(:fund_id)
    rows = SpvFiling.sec.where(provisional: false, fund_id: SpvFilingAccess.active_us_spvs.select(:id)).where(fund_id: with_cik)
    unfiled = rows.where(status: "open", checked_at: nil).or(rows.where(status: "open", checked_at: ...UNFILED_EVERY.ago))
    filed = rows.where(status: SpvFiling::PROVEN, checked_at: nil).or(rows.where(status: SpvFiling::PROVEN, checked_at: ...FILED_EVERY.ago))
    unfiled.or(filed).includes(:fund)
  end
end
