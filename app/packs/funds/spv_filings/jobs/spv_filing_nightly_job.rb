# ④ Brings every US SPV's filings up to date: each night, and for one firm (or all) after a state rule changes.
# Worked examples E4, E16 — openspec/changes/us-spv-filings/business-rules.md
class SpvFilingNightlyJob < ApplicationJob
  queue_as :low

  # @param entity_id [Integer, nil] one firm, or every firm with the SPV feature
  def perform(entity_id = nil)
    SpvFilingAccess.active_us_spvs(entity_id).find_each do |fund|
      SpvFilingSync.call(fund)
    rescue StandardError => e
      # One SPV's problem must not stop the others
      ErrorReport.notify(e, job: self, entity_id: fund.entity_id, message: "Filings could not be worked out for fund #{fund.id}")
    end
  end
end
