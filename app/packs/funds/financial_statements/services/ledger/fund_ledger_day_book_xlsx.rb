# ⑨ Excel download of the Transactions page: exactly what the page shows for its filters (dates, source, account,
# search, one transaction), every page of it. Amounts are numbers in currency units; dates are real dates in the
# user's locale format (date.formats.default, as the screen).
#
#   Every account (B): one row per line — Date · What happened · Source · Account · Debit · Credit · Note — with a
#                      blank row between transactions and a totals row (debits = credits)
#   One account (C):   one row per transaction — Date · What happened · Source · Other side · Debit · Credit · Balance —
#                      between the balance before From and the closing balance (the Balance Sheet figure)
# Worked examples E67–E69 — openspec/changes/fund-ledger-derived/business-rules.md#6-transactions-page--phase-5
class FundLedgerDayBookXlsx
  AMOUNT_FORMAT = "#,##0.00;(#,##0.00)".freeze

  # rows: the page's filtered FundLedgerDayBook::Rows (all pages). For one account: account, before (its balance
  # before From), balances (txn key → running balance) and closing
  def initialize(fund:, rows:, from:, to:, filters: nil, account: nil, before: 0, balances: {}, closing: nil)
    @fund = fund
    @rows = rows
    @from = from
    @to = to
    @filters = filters
    @account = account
    @before = before.to_d
    @balances = balances
    @closing = closing
  end

  # @return [StringIO]
  def to_stream
    package = Axlsx::Package.new
    workbook = package.workbook
    styles = build_styles(workbook)
    workbook.add_worksheet(name: @account ? "Account ledger" : "Transactions") do |sheet|
      write_title(sheet, styles)
      @account ? write_account(sheet, styles) : write_transactions(sheet, styles)
    end
    package.to_stream
  end

  private

  def build_styles(workbook)
    # The locale's screen format as an Excel number format: "%d/%m/%Y" → "dd/mm/yyyy"
    date_format = I18n.t("date.formats.default").gsub("%d", "dd").gsub("%m", "mm").gsub("%Y", "yyyy")
    {
      title: workbook.styles.add_style(b: true, sz: 14),
      heading: workbook.styles.add_style(b: true, border: { style: :thin, color: "CCCCCC", edges: [:bottom] }),
      date: workbook.styles.add_style(format_code: date_format, alignment: { horizontal: :left }),
      amount: workbook.styles.add_style(format_code: AMOUNT_FORMAT),
      total_label: workbook.styles.add_style(b: true, border: { style: :thin, color: "999999", edges: [:top] }),
      total: workbook.styles.add_style(b: true, format_code: AMOUNT_FORMAT, border: { style: :thin, color: "999999", edges: [:top] })
    }
  end

  # Fund, what the sheet is, the dates and currency, and the filters it was downloaded with
  def write_title(sheet, styles)
    what = @account ? "#{@account.name} ledger" : "Transactions"
    sheet.add_row ["#{@fund.name} — #{what}"], style: styles[:title]
    sheet.add_row ["#{I18n.l(@from)} – #{I18n.l(@to)} · #{@fund.currency}#{" · #{@filters}" if @filters.present?}"]
    sheet.add_row []
  end

  # B: every line of every transaction, debits first, a blank row between transactions
  def write_transactions(sheet, styles)
    sheet.add_row ["Date", "What happened", "Source", "Account", "Debit", "Credit", "Note"], style: styles[:heading]
    row_style = [styles[:date], nil, nil, nil, styles[:amount], styles[:amount], nil]
    @rows.each_with_index do |row, i|
      sheet.add_row [] unless i.zero?
      row.lines.each do |entry|
        # The amount goes in the Debit or the Credit column
        debit, credit = entry.debit ? [entry.amount_cents, nil] : [nil, entry.amount_cents]
        sheet.add_row [row.txn.date, row.txn.label, source_label(row), entry.account.name, units(debit), units(credit), note(row, entry)],
                      style: row_style
      end
    end
    # Every transaction downloaded: debits = credits
    sheet.add_row []
    sheet.add_row ["Total", "#{@rows.size} #{'transaction'.pluralize(@rows.size)}", nil, nil,
                   units(@rows.sum(&:debit_cents)), units(@rows.sum(&:credit_cents)), nil],
                  style: [styles[:total_label], styles[:total_label], styles[:total_label], styles[:total_label], styles[:total], styles[:total], styles[:total_label]]
    sheet.column_widths 12, 60, 18, 32, 18, 18, 24
  end

  # C: one account's ledger — balance before, one row per transaction with its running balance, closing balance
  def write_account(sheet, styles)
    sheet.add_row ["Date", "What happened", "Source", "Other side", "Debit", "Credit", "Balance"], style: styles[:heading]
    sheet.add_row [@from, "Balance before #{I18n.l(@from)}", nil, nil, nil, nil, units(@before)],
                  style: [styles[:date], nil, nil, nil, nil, nil, styles[:amount]]
    row_style = [styles[:date], nil, nil, nil, styles[:amount], styles[:amount], styles[:amount]]
    debits = credits = 0.to_d
    @rows.each do |row|
      # This account's side of the transaction (netted, in its natural sign)
      natural = row.natural_for(@account.id)
      debit = FundLedgerLegs.debit?(@account.account_type, natural)
      debit ? debits += natural.abs : credits += natural.abs
      # The account's side in the Debit or the Credit column (none when its lines net to zero)
      dr, cr = if natural.zero? then [nil, nil]
               elsif debit then [natural.abs, nil]
               else [nil, natural.abs]
               end
      sheet.add_row [row.txn.date, row.txn.label, source_label(row), row.other_side(@account.id).join(", "),
                     units(dr), units(cr), units(@balances[row.txn.key])], style: row_style
    end
    sheet.add_row []
    sheet.add_row [@to, "#{@account.name} at #{I18n.l(@to)} (#{@rows.size} #{'transaction'.pluralize(@rows.size)})", nil, nil,
                   units(debits), units(credits), units(@closing)],
                  style: [styles[:date], styles[:total_label], styles[:total_label], styles[:total_label], styles[:total], styles[:total], styles[:total]]
    sheet.column_widths 12, 60, 18, 40, 18, 18, 18
  end

  # Capital calls, Collections, … (the page's Source filter names)
  def source_label(row)
    FundLedgerDayBook::SOURCES.fetch(row.txn.kind, row.txn.kind.to_s.humanize)
  end

  # The part ("paid (net)", "settles against"); "One side only" on a transaction whose debits and credits differ (E63)
  def note(row, entry)
    [entry.note, ("One side only" unless row.balanced?)].compact.join(" · ").presence
  end

  # Cents → currency units (nil stays an empty cell)
  def units(cents)
    cents && (cents.to_d / 100).to_f
  end
end
