# ⑨ The Transactions page's Excel, built in the background (FundLedgerDayBookDownloadJob). Reuses ModelDownload's steps
# as they are — temp file, upload as a Document in the entity's tmp folder, the "Your download is ready!" alert with a
# 24-hour link, the email copy, clean-up — and replaces only the two that read model records through a List service
# and a view template: here the records are the day book's filtered transactions and the file is FundLedgerDayBookXlsx.
#
#   FundLedgerDayBookDownload.call(fund:, setting:, filters:, user:, filename:, url:)
# Worked examples E67, E68 — openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class FundLedgerDayBookDownload < ModelDownload
  # The filtered transactions, exactly as the page shows them (every page)
  def fetch_records(ctx, fund:, setting:, filters:, **)
    # Named in the alert's link and the email ("Download Transactions")
    ctx[:model_name] = "Transactions"
    ctx[:filter] = FundLedgerDayBookFilter.new(fund, setting, filters.with_indifferent_access)
    ctx[:records] = ctx[:filter].rows
    true
  rescue StandardError => e
    ctx[:errors] = e.message
    false
  end

  # The workbook: every account (B) or one account's ledger (C)
  def render_xlsx(ctx, fund:, filter:, **)
    xlsx = FundLedgerDayBookXlsx.new(fund:, rows: filter.rows, from: filter.from, to: filter.to, filters: filter.label,
                                     account: filter.account, before: filter.before, balances: filter.balances,
                                     closing: filter.closing)
    ctx[:xlsx_content] = xlsx.to_stream.read.force_encoding("ASCII-8BIT")
    true
  rescue StandardError => e
    Rails.logger.error { "Error rendering the Transactions XLSX: #{e.message}\n#{e.backtrace.first(5).join("\n")}" }
    ctx[:errors] = "Error rendering XLSX: #{e.message}"
    false
  end
end
