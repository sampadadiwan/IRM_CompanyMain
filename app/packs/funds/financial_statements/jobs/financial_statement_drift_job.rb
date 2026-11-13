# "Changed since locked" (E9, E10): compares locked statements' frozen figures with today's records and stores the
# result on each (FinancialStatement#check_drift!), so the Statements list, the statement page, its comparative column
# and the drill-down only read it. A comparison is a full recalculation of the statement, so it never runs in a web
# request:
#   FinancialStatementDriftJob.perform_later(statement.id)   "Check now" on a locked statement
#   FinancialStatementDriftJob.perform_later                 nightly (sidekiq-cron): every locked statement, one at a time
# A statement that fails to compare is logged and skipped; the others still run.
class FinancialStatementDriftJob < ApplicationJob
  queue_as :low

  def perform(statement_id = nil)
    scope = FinancialStatement.where(status: "locked")
    scope = scope.where(id: statement_id) if statement_id
    # One at a time, in id order: off-peak and never more than one statement's calculation in memory
    scope.find_each do |statement|
      statement.check_drift!
    rescue StandardError => e
      Rails.logger.error { "FinancialStatementDriftJob: statement #{statement.id} (fund #{statement.fund_id}) not compared: #{e.message}" }
    end
  end
end
