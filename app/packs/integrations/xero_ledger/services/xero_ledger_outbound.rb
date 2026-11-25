# ② To Xero (xero-fund-ledger-sync D7, D8): each closed month's approved movements of the To Xero accounts are
# posted as one Xero manual journal, balanced against the Xero clearing account. What Xero already holds for the
# month is read back from Xero (CapHive's journals by narration), so a later change posts only the difference and
# a retry never posts twice. Xero is never edited. Journals that came from Xero (refs XERO-…) are left out (no
# echo). A month Xero refuses (period locked, archived account) fails alone. Worked examples H4, E7–E10, X6.
class XeroLedgerOutbound
  def initialize(connection, api, accounts)
    @connection = connection
    @api = api
    @accounts = accounts
    @fund = connection.owner
  end

  def self.prefix(fund) = "CapHive F#{fund.id} · "

  # @return [Hash] written:, skipped:, failed:, errors: [String]
  def call(months)
    out = { written: 0, skipped: 0, failed: 0, errors: [] }
    codes = outbound_codes
    return out if codes.empty? || months.empty?

    clearing = @connection.settings_hash["xero_clearing_code"].presence
    unless clearing
      out[:failed] += 1
      out[:errors] << "Choose the Xero clearing account on the Mapping tab"
      return out
    end
    months.each do |month|
      result = sync_month(month, codes, clearing)
      if result.is_a?(String)
        out[:failed] += 1
        out[:errors] << "#{I18n.l(month, format: '%b %Y')}: #{result}"
      else
        out[result == :unchanged ? :skipped : :written] += 1
      end
    end
    out
  end

  # ④ — { code => amount (+ debit) } CapHive has posted for the month
  def posted(month)
    journals = @api.manual_journals(narration_prefix: self.class.prefix(@fund), from: month, to: month.end_of_month)
    journals.select { |j| j["Status"] == "POSTED" }.flat_map { |j| Array(j["JournalLines"]) }
            .each_with_object(Hash.new(0.to_d)) { |line, h| h[line["AccountCode"].to_s] += BigDecimal(line["LineAmount"].to_s) }
  end

  # ④ — { code => amount (+ debit) } the ledger says for the month
  def wanted(month, codes = outbound_codes)
    moves = movements(month)
    types = FinancialStatementAccount.where(id: codes.values).pluck(:id, :account_type).to_h
    codes.transform_values do |account_id|
      natural = moves.fetch(account_id, 0.to_d) / 100
      FundLedgerLegs::DEBIT_TYPES.include?(types[account_id]) ? natural : -natural
    end
  end

  private

  # { Xero code => ledger account id }, one Xero account per ledger account
  def outbound_codes
    IntegrationAccountMapping.outbound.where(integration_connection_id: @connection.id).where.not(code: nil)
                             .order(:id).pluck(:code, :target_id).uniq(&:last).to_h
  end

  def sync_month(month, codes, clearing)
    have = posted(month)
    delta = wanted(month, codes).to_h { |code, amount| [code, (amount - have.fetch(code, 0.to_d)).round(2)] }.reject { |_, a| a.abs < BigDecimal("0.01") }
    return :unchanged if delta.empty?

    corrections = have.empty? ? nil : count_journals(month)
    lines = delta.map { |code, amount| { AccountCode: code, LineAmount: amount.to_f, Description: line_description } }
    lines << { AccountCode: clearing, LineAmount: -delta.values.sum.to_f, Description: "CapHive clearing" }
    journal = @api.create_manual_journal(narration: narration(month, corrections), date: month.end_of_month, lines:)
    link!(month, journal, corrections)
    :written
  rescue IntegrationProvider::Rejected => e
    e.plain || e.message
  end

  def count_journals(month)
    @api.manual_journals(narration_prefix: self.class.prefix(@fund), from: month, to: month.end_of_month).size
  end

  def narration(month, corrections)
    text = "#{self.class.prefix(@fund)}#{I18n.l(month, format: '%b %Y')} · #{@fund.name}"
    corrections ? "#{text} · correction #{corrections}" : text
  end

  def line_description = "CapHive ledger"

  # The CapHive record a posted journal is linked to (xero-statements-funds: the statements setting instead)
  def link_local = FundLedgerSetting.find_by(fund_id: @fund.id)

  def link!(month, journal, corrections)
    return unless journal

    setting = link_local
    IntegrationRecordLink.create!(entity_id: @connection.entity_id, integration_connection: @connection, local: setting,
                                  external_type: "ManualJournal #{month.strftime('%Y-%m')} ##{(corrections || 0) + 1}",
                                  external_id: journal["ManualJournalID"].to_s, origin: "caphive", last_synced_at: Time.current)
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    nil
  end

  # { ledger account id => cents (natural) } over the month's approved transactions, Xero's own journals left out
  def movements(month)
    setting = FundLedgerSetting.find_by(fund_id: @fund.id)
    from = [month, setting.go_live_date].max
    context = FundLedgerContext.for(@fund, start_date: from, end_date: month.end_of_month)
    return {} unless context

    echo = FundLedgerJournal.where(fund_id: @fund.id).where("import_ref LIKE ?", "XERO-%").pluck(:id).to_set { |id| "journal:#{id}" }
    FundLedgerDayBook.new(context, from:, to: month.end_of_month).rows.each_with_object(Hash.new(0.to_d)) do |row, out|
      next if echo.include?(row.txn.key)

      row.lines.each { |entry| out[entry.account.id] += entry.natural_cents.to_d }
    end
  end
end
