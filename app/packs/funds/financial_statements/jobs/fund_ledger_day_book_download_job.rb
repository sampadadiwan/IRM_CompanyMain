# ⑨ Excel download of the Transactions page, off the web request: a large fund's day book (every call, payment,
# distribution, trade, entry and journal since go-live, plus holding values) can take a while to work out, and a
# request waiting on it would hold a web worker other users need. Modelled on ModelDownloadJob.
#
# X25 — the requester and their access are checked again here, when the job runs: the click was authorized, but the
# user may have lost access to the fund (or the entity the Fund ledger permission) since.
# Worked examples E67–E69, X25 — openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class FundLedgerDayBookDownloadJob < ApplicationJob
  queue_as :low
  # A failed file is reported to the user (below); they can click again, so no silent retries
  sidekiq_options retry: 0

  # @param fund_id [Integer] the fund whose Transactions page was open
  # @param filters [Hash] FundLedgerDayBookFilter#to_params (string keys): from, to, source, account_id, search, txn
  # @param user_id [Integer] the requester
  def perform(fund_id:, filters:, user_id:)
    user = User.find(user_id)
    # X25 — today's access for today's user: a fund they can still see, a ledger they may still read, still on
    fund = Pundit.policy_scope!(user, Fund).find(fund_id)
    setting = FundLedgerSetting.find_by!(fund_id: fund.id)
    raise Pundit::NotAuthorizedError, "You no longer have access to this fund's ledger" unless Pundit.policy!(user, setting).transactions?
    raise StandardError, "The ledger is off for this fund" unless setting.active?

    send_notification("Your Transactions download is being prepared...", user_id)
    result = FundLedgerDayBookDownload.call(fund:, setting:, filters:, user:, filename: filename(fund, filters),
                                            url: Rails.application.routes.url_helpers.fund_ledger_transactions_path(filters.merge("fund_id" => fund.id)))
    raise StandardError, result[:errors] || "Unknown error generating the download" unless result.success?
  rescue StandardError => e
    Rails.logger.error { "FundLedgerDayBookDownloadJob error: #{e.message}" }
    send_notification("Error generating the #{FundLedgerTerms.t(:day_book)} download: #{e.message}", user_id, "danger")
    raise e
  end

  private

  # e.g. alpha-aif-i-transactions-2026-03-31-to-2026-06-30.xlsx (machine dates: a file name, not a screen)
  def filename(fund, filters)
    "#{fund.name.parameterize}-transactions-#{filters['from']}-to-#{filters['to']}.xlsx"
  end
end
