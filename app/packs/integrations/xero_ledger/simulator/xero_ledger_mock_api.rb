# Xero for a fund's books, mocked in process (xero-fund-ledger-sync D11): everything XeroMockApi answers, plus
# manual journals (POST and GET /api.xro/2.0/ManualJournals, with Xero's balance, account and period-lock
# checks) and a balance sheet over every balance-sheet account. Worked examples H4, E7, X6.
class XeroLedgerMockApi < XeroMockApi
  BALANCE_SECTIONS = [["Bank", %w[BANK]], ["Current Assets", %w[CURRENT]], ["Fixed Assets", %w[FIXED]],
                      ["Current Liabilities", %w[CURRLIAB]], ["Non-current Liabilities", %w[TERMLIAB]], ["Equity", %w[EQUITY]]].freeze

  def consent_key = "xero_ledger"

  private

  def route(request)
    if request.host == API && request.path == "/api.xro/2.0/ManualJournals"
      return unauthorized unless live?(bearer(request))
      return problem(403, "Forbidden", "AuthorizationUnsuccessful") unless request.get_header("HTTP_XERO_TENANT_ID") == @connection.external_account_id

      return request.post? ? create_manual_journal(request) : list_manual_journals(request)
    end
    super
  end

  def balance_sheet(params)
    cols = months(params["date"], params["periods"])
    return validation("date is not a valid date") unless cols

    sections = BALANCE_SECTIONS.filter_map do |title, types|
      accts = accounts.select { |a| types.include?(a.fields["Type"]) }
      section(title, accts, cols) if accts.any?
    end
    report("BalanceSheet", "Balance Sheet", cols.map { |m| m.end_of_month.strftime("%-d %b %Y") }, sections)
  end

  # Xero's checks: lines balance, accounts exist and are active, the date is after the period lock date
  def create_manual_journal(request)
    body = JSON.parse(request.body.read.presence || "{}")
    journal = Array(body["ManualJournals"]).first
    return validation("ManualJournals is required") unless journal.is_a?(Hash)

    lines = Array(journal["JournalLines"])
    date = Date.iso8601(journal["Date"].to_s)
    error = journal_error(lines, date)
    return validation(error) if error

    record = IntegrationSimulatedRecord.write!(@connection, "ManualJournal", { "Narration" => journal["Narration"].to_s, "Date" => date.iso8601,
                                                                               "Status" => journal["Status"].presence || "DRAFT", "JournalLines" => lines },
                                               origin: "mock")
    json(200, ManualJournals: [journal_json(record)])
  rescue JSON::ParserError, Date::Error
    validation("The request body is not valid")
  rescue IntegrationSimulatorSchema::Invalid => e
    validation(e.message)
  end

  def journal_error(lines, date)
    return "A manual journal needs at least two lines" if lines.size < 2

    codes = accounts.index_by { |a| a.fields["Code"] }
    lines.each do |line|
      account = codes[line["AccountCode"].to_s]
      return "Account code '#{line['AccountCode']}' is not a valid code for this document." unless account
      return "Account code '#{line['AccountCode']}' has been archived, or has been deleted." if account.fields["Status"] == "ARCHIVED"
    end
    return "The total debits must equal the total credits." unless lines.sum { |l| BigDecimal(l["LineAmount"].to_s) }.abs < BigDecimal("0.01")

    lock = store.of_type("Organisation").first&.fields&.dig("PeriodLockDate")
    "The document date cannot be before the period lock date." if lock.present? && date <= Date.iso8601(lock.to_s)
  end

  def list_manual_journals(request)
    where = request.params["where"].to_s
    prefix = where[/Narration\.StartsWith\("([^"]*)"\)/, 1].to_s
    dates = where.scan(/DateTime\((\d+), (\d+), (\d+)\)/).map { |y, m, d| Date.new(y.to_i, m.to_i, d.to_i) }
    rows = store.of_type("ManualJournal").order(:id).to_a.select do |r|
      date = Date.iso8601(r.fields["Date"].to_s)
      r.fields["Narration"].to_s.start_with?(prefix) && (dates.empty? || date.between?(dates.first, dates.last))
    end
    json(200, ManualJournals: rows.map { |r| journal_json(r) })
  end

  def journal_json(record)
    { ManualJournalID: record.external_id, Narration: record.fields["Narration"], Date: record.fields["Date"], Status: record.fields["Status"],
      LineAmountTypes: "NoTax", JournalLines: record.fields["JournalLines"] }
  end
end
