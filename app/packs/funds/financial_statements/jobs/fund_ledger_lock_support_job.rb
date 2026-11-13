# ⑫ "Ledger support as locked" (docs/modules/accounting/fund_ledger_cfo_review.md A3): when a ledger statement set is
# locked, its Excel — statements, checks, trial balance, every figure's ledger lines and every transaction since go-live —
# is built once and kept with the set. The locked figures are frozen, but the drill-down and the Excel's Ledger sheet are
# worked out from today's records: after a later correction they no longer match what was signed. This file does, for
# good. Built off the web request (a large fund's transactions take a while).
#
# Filed in the firm's private "Ledger support" folder (no access rights: never listed in the fund's documents, so never
# shown to investors or advisors); downloaded only through the statement page, after the statement is authorized
# (FinancialStatementsController#support). A relock after an unlock files a new one; the latest is the one shown.
# Worked examples E89, E90 — openspec/changes/fund-ledger-derived/business-rules.md#8-cfo-review--phase-7
class FundLedgerLockSupportJob < ApplicationJob
  OWNER_TAG = "Ledger support".freeze
  FOLDER_NAME = "Ledger support".freeze

  queue_as :low
  retry_on StandardError, attempts: 3, wait: :polynomially_longer
  discard_on ActiveRecord::RecordNotFound

  def perform(statement_id)
    statement = FinancialStatement.find(statement_id)
    # Only for a set still locked, of a fund whose ledger counts in its period
    return unless statement.locked? && ledger?(statement)

    stream = FinancialStatementXlsx.new(statement, support: true).to_stream
    # The document and the "Ledger support" folder (created on the first lock) are search-indexed; outside a web request
    # there is no default Chewy strategy, so a job must name one (as DocumentDownloadJob does) — without it the first
    # indexed save raises Chewy::UndefinedUpdateStrategy and no support file is ever filed
    Chewy.strategy(:sidekiq) do
      Tempfile.create(["ledger-support", ".xlsx"], binmode: true) do |file|
        file.write(stream.read)
        file.rewind
        document = Document.new(name: document_name(statement), folder: folder(statement), entity: statement.entity, owner: statement,
                                owner_tag: OWNER_TAG, orignal: true, user: statement.locked_by, send_email: false)
        document.file = file
        document.save!
      end
    end
  end

  # The latest support file of a statement set (nil until the job has run)
  def self.document_for(statement)
    Document.where(owner: statement, owner_tag: OWNER_TAG).order(:id).last
  end

  private

  def ledger?(statement)
    FundLedgerContext.for(statement.fund, start_date: statement.start_date, end_date: statement.end_date).present?
  rescue FundLedgerContext::SpansGoLive
    false
  end

  # e.g. "Ledger support as locked — Alpha AIF I — 01/04/2026 – 30/06/2026 (locked 15/07/2026)"
  def document_name(statement)
    "#{FundLedgerTerms.t(:audit_support)} — #{statement.fund.name} — #{statement.period_label} (locked #{I18n.l(statement.locked_at.to_date)})"
  end

  # The firm's private folder for these files, next to the downloads' tmp folder (as ModelDownload)
  def folder(statement)
    root = statement.entity.root_folder
    root.children.where(entity_id: statement.entity_id, name: FOLDER_NAME).first_or_create
  end
end
