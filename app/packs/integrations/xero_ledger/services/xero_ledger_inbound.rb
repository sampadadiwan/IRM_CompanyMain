# ① From Xero (xero-fund-ledger-sync D5, D6): each closed month's movements of the From Xero accounts become one
# ledger journal of the fund, balanced against the fund's clearing account and waiting for approval — prepared by
# the admin who connected Xero, so someone else approves (the ledger's two-person rule).
#   new month                 → journal XERO-<conn>-<YYYY-MM>, submitted
#   changed, still waiting    → the same journal's lines replaced (submitted again)
#   changed, approved         → a correcting journal …-C<n> with the differences (a waiting one is replaced)
#   unchanged                 → nothing
# Worked examples H3, E2–E6, X5.
class XeroLedgerInbound
  def initialize(connection, api, accounts)
    @connection = connection
    @api = api
    @accounts = accounts
    @fund = connection.owner
  end

  # @return [Hash] written:, skipped:, failed:, errors: [String]
  def call(months)
    out = { written: 0, skipped: 0, failed: 0, errors: [] }
    mappings = IntegrationAccountMapping.inbound.where(integration_connection_id: @connection.id).to_a
    return out if mappings.empty? || months.empty?

    clearing = clearing_account
    unless clearing
      out[:failed] += 1
      out[:errors] << "Choose the CapHive clearing account on the Mapping tab"
      return out
    end
    figures = monthly_figures(mappings, months)
    months.each do |month|
      lines = lines_for(mappings, figures, month)
      result = sync_month(month, lines, clearing)
      out[result == :unchanged ? :skipped : :written] += 1 unless result.is_a?(String)
      next unless result.is_a?(String)

      out[:failed] += 1
      out[:errors] << "#{I18n.l(month, format: '%b %Y')}: #{result}"
    end
    out
  end

  def self.ref(connection, month) = "XERO-#{connection.id}-#{month.strftime('%Y-%m')}"

  private

  def clearing_account
    id = @connection.settings_hash["clearing_account_id"]
    id && FinancialStatementAccount.find_by(id:, fund_id: @fund.id)
  end

  # { AccountID => { month => amount } }: P&L accounts their month's amount, balance-sheet accounts the change in
  # their month-end balance (one balance-sheet call more for the month before the first)
  def monthly_figures(mappings, months)
    last = months.max
    count = months.size
    figures = XeroReportParser.totals(@api.profit_and_loss(last, periods: count - 1))
    return figures unless mappings.any?(&:balance_sheet?)

    balances = XeroReportParser.totals(@api.balance_sheet(last.end_of_month, periods: count - 1))
    before = XeroReportParser.totals(@api.balance_sheet((months.min << 1).end_of_month, periods: 0))
    mappings.select(&:balance_sheet?).each do |mapping|
      id = mapping.external_id
      series = (balances[id] || {}).merge(before[id] || {})
      figures[id] = months.index_with { |m| series.fetch(m, 0).to_d - series.fetch(m << 1, 0).to_d }
    end
    figures
  end

  # { ledger account id => cents (natural sign) } for one month
  def lines_for(mappings, figures, month)
    mappings.each_with_object(Hash.new(0.to_d)) do |mapping, lines|
      amount = figures.dig(mapping.external_id, month).to_d
      lines[mapping.target_id] += (amount * 100).round(2) unless amount.zero?
    end.reject { |_, cents| cents.abs < 1 }
  end

  def sync_month(month, lines, clearing)
    ref = self.class.ref(@connection, month)
    base = FundLedgerJournal.find_by(fund_id: @fund.id, import_ref: ref)
    return lines.empty? ? :unchanged : save_journal(FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id), ref, month, lines, clearing) unless base
    return replace_if_changed(base, month, lines, clearing) if base.editable?

    correct(base, ref, month, lines, clearing)
  end

  # E3 — the difference against everything approved for the month; a waiting correction is replaced
  def correct(base, ref, month, lines, clearing)
    corrections = FundLedgerJournal.where(fund_id: @fund.id).where("import_ref LIKE ?", "#{ref}-C%").order(:id).to_a
    approved = [base] + corrections.select(&:approved?)
    booked = approved.flat_map(&:lines).reject { |l| l.financial_statement_account_id == clearing.id }
                     .each_with_object(Hash.new(0.to_d)) { |l, h| h[l.financial_statement_account_id] += l.amount_cents.to_d }
    delta = (lines.keys | booked.keys).index_with { |id| lines.fetch(id, 0.to_d) - booked.fetch(id, 0.to_d) }.reject { |_, c| c.abs < 1 }
    waiting = corrections.find(&:editable?)
    return replace_if_changed(waiting, month, delta, clearing) if waiting
    return :unchanged if delta.empty?

    save_journal(FundLedgerJournal.new(fund: @fund, entity_id: @fund.entity_id), "#{ref}-C#{corrections.size + 1}", month, delta, clearing,
                 correction: corrections.size + 1)
  end

  def replace_if_changed(journal, month, lines, clearing)
    current = journal.lines.reject { |l| l.financial_statement_account_id == clearing.id }
                     .to_h { |l| [l.financial_statement_account_id, l.amount_cents.to_d] }
    return :unchanged if current == lines

    if lines.empty?
      journal.lines.each(&:mark_for_destruction)
      return journal.destroy ? :written : journal.errors.full_messages.to_sentence
    end
    save_journal(journal, journal.import_ref, month, lines, clearing, replace: true)
  end

  def save_journal(journal, ref, month, lines, clearing, replace: false, correction: nil)
    preparer = @connection.connected_by
    return "No preparer: reconnect Xero as a company admin" unless preparer

    attrs = { kind: "adjustment", journal_date: month.end_of_month, description: description(month, correction || correction_of(ref)),
              lines_attributes: line_attributes(journal, lines, clearing, replace) }
    attrs[:import_ref] = ref if journal.new_record?
    saved = FundLedgerJournalAction.save(journal, attrs, user: preparer)
    return saved.error unless saved.ok?

    FundLedgerJournalAction.submit(journal, user: preparer)
    :written
  end

  def correction_of(ref) = ref[/-C(\d+)\z/, 1]&.to_i

  def description(month, correction)
    text = "Xero · #{I18n.l(month, format: '%b %Y')}"
    correction ? "#{text} · correction #{correction}" : text
  end

  # The lines plus the clearing line that balances them (natural signs: assets/expenses one side, the rest the other)
  def line_attributes(journal, lines, clearing, replace)
    types = FinancialStatementAccount.where(id: lines.keys).pluck(:id, :account_type).to_h
    imbalance = lines.sum { |id, cents| FundLedgerLegs::DEBIT_TYPES.include?(types[id]) ? cents : -cents }
    clearing_cents = FundLedgerLegs::DEBIT_TYPES.include?(clearing.account_type) ? -imbalance : imbalance
    wanted = lines.merge(clearing.id => clearing_cents).reject { |_, c| c.abs < 1 }
    attrs = wanted.each_with_index.to_h { |(id, cents), i| [i.to_s, { financial_statement_account_id: id, amount_cents: cents }] }
    return attrs unless replace

    journal.lines.each_with_index { |line, i| attrs["old#{i}"] = { id: line.id, _destroy: "1" } }
    attrs
  end
end
