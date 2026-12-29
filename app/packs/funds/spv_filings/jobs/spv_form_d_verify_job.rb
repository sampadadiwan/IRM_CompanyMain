# ⑥ Checks one Form D against the SEC's public record, after proof is uploaded or when someone asks, and tells that
# person the result. Worked examples H10, X9–X11 — openspec/changes/us-spv-filings/business-rules.md
class SpvFormDVerifyJob < ApplicationJob
  queue_as :low

  # The SEC being down is worth another try only when nobody is waiting for the answer
  retry_on SecEdgarClient::Unavailable, wait: :polynomially_longer, attempts: 3 do |job, error|
    Rails.logger.warn("[SpvFormDVerifyJob] filing #{job.arguments.first}: #{error.message}")
  end
  discard_on ActiveRecord::RecordNotFound

  # @param user_id [Integer, nil] who pressed Check again
  def perform(filing_id, user_id = nil)
    filing = SpvFiling.find(filing_id)
    result = check(filing, waiting: user_id.present?)
    tell(filing, user_id, result) if user_id
  end

  private

  # A symbol of spv_filings.checks: the outcome, or why there is none
  def check(filing, waiting:)
    SpvFormDVerification.call(filing)
  rescue SecEdgarClient::NotConfigured => e
    failed(filing, e, :not_configured)
  rescue SecEdgarClient::UnknownCik => e
    failed(filing, e, :unknown_cik)
  rescue SecEdgarClient::Throttled => e
    failed(filing, e, :unavailable)
  rescue SecEdgarClient::Unavailable => e
    raise unless waiting

    failed(filing, e, :unavailable)
  rescue FormDDocument::Unreadable => e
    # The SEC may have changed its format: a person should look
    ErrorReport.notify(e, job: self, entity_id: filing.entity_id, message: "Form D of filing #{filing.id} could not be read")
    :unreadable
  end

  def failed(filing, error, key)
    Rails.logger.warn("[SpvFormDVerifyJob] filing #{filing.id}: #{error.class} #{error.message}")
    key
  end

  def tell(filing, user_id, result)
    good = result == :verified
    # The page's content reloads itself from its own address, which checks access again
    Turbo::StreamsChannel.broadcast_replace_to(filing, :check, target: "spv_filing_detail", partial: "spv_filings/ping", locals: { filing: })
    UserAlert.new(user_id:, entity_id: filing.entity_id, level: good ? "success" : "danger",
                  message: I18n.t("spv_filings.checks.#{result}", accession: filing.accession_number, cik: filing.fund.spv_offering&.cik)).broadcast
  end
end
