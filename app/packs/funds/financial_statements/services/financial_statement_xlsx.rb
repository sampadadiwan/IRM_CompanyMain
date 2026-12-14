# Excel download of a statement set: one sheet per statement (H19), the same rows and columns as the
# screen, amounts as numbers in currency units, and a Checks sheet. Drafts say DRAFT in the title.
# Worked examples H19 — openspec/changes/fund-financial-statements/design.md#worked-examples
class FinancialStatementXlsx
  # Rows printed bold with a rule above
  TOTAL_ROW_TYPES = %w[subtotal net_result opening closing].freeze
  # Parts of the Balance Sheet's "Assets = Liabilities + Partners' capital" line
  BALANCE_LINE_KEYS = %w[assets liabilities capital].freeze
  # The trial balance's amount columns (FundLedgerTrialBalance::Row), in sheet order
  TB_COLUMNS = %i[opening_dr opening_cr debits credits closing_dr closing_cr other_cents].freeze

  # support: true — the "Ledger support as locked" file (FundLedgerLockSupportJob): adds every transaction since go-live
  def initialize(statement, support: false)
    @statement = statement
    @fund = statement.fund
    @support = support
  end

  # @return [StringIO]
  def to_stream
    package = Axlsx::Package.new
    workbook = package.workbook
    styles = build_styles(workbook)
    used_names = []
    # One sheet per statement, in the fund's statement order
    @statement.statements.each do |statement_data|
      workbook.add_worksheet(name: sheet_name(statement_data["name"], used_names)) do |sheet|
        write_statement(sheet, statement_data, styles)
      end
    end
    workbook.add_worksheet(name: "Checks") { |sheet| write_checks(sheet, styles) }
    # Fund ledger (E44): the legs behind each figure, and income by tax type
    ledger = ledger_context
    if ledger
      # H36: the trial balance (opening, debits, credits, closing per account) — the auditor's first request
      workbook.add_worksheet(name: "Trial balance") { |sheet| write_trial_balance(sheet, styles, ledger) }
      workbook.add_worksheet(name: "Ledger") { |sheet| write_ledger(sheet, styles, ledger) }
      workbook.add_worksheet(name: "Income by tax type") { |sheet| write_tax_summary(sheet, styles) }
      # E89: the support as locked also holds every transaction since go-live, both sides
      workbook.add_worksheet(name: "Transactions") { |sheet| write_transactions(sheet, styles, ledger) } if @support
    end
    package.to_stream
  end

  private

  def build_styles(workbook)
    {
      title: workbook.styles.add_style(b: true, sz: 14),
      # Real dates in the locale's format (as the Transactions Excel)
      date: workbook.styles.add_style(format_code: I18n.t("date.formats.default").gsub("%d", "dd").gsub("%m", "mm").gsub("%Y", "yyyy"),
                                      alignment: { horizontal: :left }),
      header: workbook.styles.add_style(b: true, alignment: { horizontal: :right }, border: { style: :thin, color: "CCCCCC", edges: [:bottom] }),
      heading: workbook.styles.add_style(b: true),
      amount: workbook.styles.add_style(format_code: "#,##0.00;(#,##0.00)"),
      total: workbook.styles.add_style(b: true, format_code: "#,##0.00;(#,##0.00)", border: { style: :thin, color: "999999", edges: [:top] })
    }
  end

  def write_statement(sheet, statement_data, styles)
    columns = statement_data["columns"]
    # Title block: fund, statement, period, draft marker
    sheet.add_row ["#{@fund.name} — #{statement_data['name']}#{' (DRAFT)' unless @statement.locked?}"], style: styles[:title]
    sheet.add_row ["#{@statement.period_label} · #{@fund.currency}"]
    sheet.add_row []
    # Column headings, with the comparative's source note under each
    sheet.add_row [""] + columns.pluck("label"), style: [nil] + Array.new(columns.size, styles[:header])
    sheet.add_row [""] + columns.map { |c| c["note"].to_s }
    statement_data["rows"].each do |row|
      if row["row_type"] == "heading"
        sheet.add_row [row["label"]], style: styles[:heading]
        next
      end
      # Cents → currency units; totals ruled and bold
      values = columns.map { |c| row["values"][c["key"]].nil? ? nil : (row["values"][c["key"]].to_d / 100).to_f }
      style = TOTAL_ROW_TYPES.include?(row["row_type"]) ? styles[:total] : styles[:amount]
      label = row["row_type"] == "account" ? "    #{row['label']}" : row["label"]
      sheet.add_row [label] + values, style: [row["row_type"] == "account" ? nil : styles[:heading]] + Array.new(columns.size, style)
    end
    # Balance Sheet: the Assets = Liabilities + Partners' capital line, per column
    if statement_data["balance_line"]
      sheet.add_row []
      line_text = columns.map do |c|
        line = statement_data["balance_line"][c["key"]]
        amounts = BALANCE_LINE_KEYS.map { |k| ActiveSupport::NumberHelper.number_to_delimited((line[k].to_d / 100).round(2).to_s("F")) }
        "#{amounts[0]} = #{amounts[1]} + #{amounts[2]} #{line['balanced'] ? '✓' : '✗'}"
      end
      sheet.add_row ["Assets = Liabilities + Partners' capital"] + line_text, style: styles[:heading]
    end
    sheet.column_widths(*([45] + Array.new(columns.size, 22)))
  end

  def write_checks(sheet, styles)
    sheet.add_row ["Checks — #{@statement.period_label}"], style: styles[:title]
    sheet.add_row %w[Check Result Difference Note], style: styles[:heading]
    @statement.checks_list.each do |check|
      diff = check["diff"].nil? ? nil : (check["diff"].to_d / 100).to_f
      sheet.add_row [FinancialStatementCalculator.check_label(check["key"]), check["status"].capitalize, diff, check["note"].to_s],
                    style: [nil, nil, styles[:amount], nil]
    end
    # Review D1: why it was locked with a warning, where the auditor reads it
    if @statement.locked? && @statement.lock_reason.present?
      sheet.add_row []
      sheet.add_row ["Locked #{I18n.l(@statement.locked_at.to_date)} by #{@statement.locked_by&.full_name} — reason: #{@statement.lock_reason}"], style: styles[:heading]
    end
    sheet.column_widths 30, 12, 18, 90
  end

  # H36: one row per account — opening, debits and credits of the period, closing — and what the transactions don't
  # itemise, so each row reconciles to the statements (FundLedgerTrialBalance)
  def write_trial_balance(sheet, styles, ledger)
    tb = FundLedgerTrialBalance.new(@statement, ledger)
    sheet.add_row ["Trial balance — #{@statement.period_label} · #{@fund.currency}"], style: styles[:title]
    sheet.add_row ["Balances since the #{FundLedgerTerms.t(:ledger_start).downcase}; P&L accounts carry their result since then. Not itemised: uploaded running-total entries."]
    sheet.add_row ["Account", "Type", "Opening Dr", "Opening Cr", "Debits", "Credits", "Closing Dr", "Closing Cr", "Not itemised"], style: styles[:heading]
    units = ->(cents) { cents.to_d.zero? ? nil : (cents.to_d / 100).to_f }
    row_style = [nil, nil] + Array.new(7, styles[:amount])
    tb.rows.each do |row|
      sheet.add_row [row.account.name, FinancialStatementAccount::TYPE_LABELS[row.account.account_type], *TB_COLUMNS.map { |a| units.call(row[a]) }],
                    style: row_style
    end
    total = tb.totals
    sheet.add_row ["Total", nil, *TB_COLUMNS.first(6).map { |a| (total[a] / 100).to_f }, nil],
                  style: [styles[:heading], nil] + Array.new(7, styles[:total])
    sheet.column_widths 38, 18, 16, 16, 16, 16, 16, 16, 16
  end

  # E89: every transaction since the go-live eve, one row per line (debits first), as the Transactions page shows it
  def write_transactions(sheet, styles, ledger)
    sheet.add_row ["Transactions — #{I18n.l(ledger.base_date)} to #{I18n.l(@statement.end_date)} · as locked"], style: styles[:title]
    sheet.add_row ["Date", "What happened", "Account", "Debit", "Credit", "Note"], style: styles[:heading]
    line_style = [styles[:date], nil, nil, styles[:amount], styles[:amount], nil]
    FundLedgerDayBook.new(ledger, from: ledger.base_date, to: @statement.end_date).rows.each do |row|
      row.lines.each do |entry|
        amount = (entry.amount_cents / 100).to_f
        sheet.add_row [row.txn.date, row.txn.label, entry.account.name, (amount if entry.debit), (amount unless entry.debit), entry.note.to_s],
                      style: line_style
      end
    end
    sheet.column_widths 12, 60, 34, 18, 18, 30
  end

  def ledger_context
    FundLedgerContext.for(@fund, start_date: @statement.start_date, end_date: @statement.end_date)
  rescue FundLedgerContext::SpansGoLive
    nil
  end

  # Every account with a balance, then its legs since go-live (date, what happened, amount)
  def write_ledger(sheet, styles, ledger)
    sheet.add_row ["Ledger — #{@statement.period_label}"], style: styles[:title]
    sheet.add_row ["Account", "Date", "What happened", "Amount"], style: styles[:heading]
    accounts = FinancialStatementAccount.where(fund_id: @fund.id).order(:account_type, :name).to_a
    # One shared cache: every source query runs once for all accounts, not once per account
    shared = {}
    accounts.each do |account|
      figure = @statement.figures.dig(account.id, "balance").to_d
      next if figure.zero?

      FundLedgerLegs.new(ledger, account:, from: ledger.base_date, to: @statement.end_date, figure_cents: figure, shared:).legs.each do |leg|
        sheet.add_row [account.name, leg.date, leg.label, (leg.amount_cents / 100).to_f], style: [nil, nil, nil, styles[:amount]]
      end
    end
    sheet.column_widths 30, 12, 70, 18
  end

  def write_tax_summary(sheet, styles)
    sheet.add_row ["Income by tax type — #{@statement.period_label}"], style: styles[:title]
    sheet.add_row ["Tax type", "This period", "Year to date"], style: styles[:heading]
    FundLedgerTaxSummary.new(@statement).rows.each do |row|
      sheet.add_row [row[:label], (row[:period] / 100).to_f, (row[:ytd] / 100).to_f], style: [nil, styles[:amount], styles[:amount]]
    end
    sheet.column_widths 30, 18, 18
  end

  # Excel sheet names: 31 characters, no []:*?/\ and unique
  def sheet_name(name, used)
    base = name.to_s.gsub(%r{[\[\]:*?/\\]}, " ").strip[0, 31].presence || "Statement"
    candidate = base
    n = 2
    while used.include?(candidate.downcase)
      candidate = "#{base[0, 25]} #{n}"
      n += 1
    end
    used << candidate.downcase
    candidate
  end
end
