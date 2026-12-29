# ⑦ Once a day: chases unconfirmed first sale dates, and reminds once about filings due within a week and once when they
# are overdue. Worked examples E17, E25, E26 — openspec/changes/us-spv-filings/business-rules.md
class SpvFilingReminderJob < ApplicationJob
  queue_as :low

  def perform
    @today = Time.zone.today
    SpvFilingAccess.active_us_spvs.includes(:spv_offering).find_each do |fund|
      remind(fund)
    rescue StandardError => e
      ErrorReport.notify(e, job: self, entity_id: fund.entity_id, message: "Filing reminders failed for fund #{fund.id}")
    end
  end

  private

  def remind(fund)
    SpvFilingNotices.confirm_first_sale(fund.spv_offering) if fund.spv_offering&.awaiting_confirmation?

    # Provisional rows are covered by the chase above
    rows = SpvFiling.open_rows.where(fund_id: fund.id, provisional: false)
    once(rows.due_within(@today, SpvFiling::REMINDER_DAYS), :reminded_on) { |due| SpvFilingNotices.due_soon(fund, due) }
    once(rows.overdue_on(@today), :overdue_notified_on) { |late| SpvFilingNotices.overdue(fund, late) }
  end

  # Marked before sending: a run that dies midway misses a reminder rather than repeating it
  def once(scope, column)
    filings = scope.where(column => nil).to_a
    return if filings.empty?

    SpvFiling.where(id: filings.map(&:id)).update_all(column => @today)
    yield filings
  end
end
