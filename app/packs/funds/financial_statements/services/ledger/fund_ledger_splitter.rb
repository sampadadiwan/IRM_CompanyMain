# ⑩ The amounts the fund's splits move, per transaction: for each split, how much of its recipe line (FundLedgerSplit
# ::PARTS) moves to its account. FundLedgerLegDeriver adds them to the balances; FundLedgerLegs to the transactions'
# lines — both from this one list, so the statements and the Transactions page can't disagree.
#
# A carve never unbalances a transaction: the line shrinks by exactly what the split takes, and the split's account
# takes it in the same direction (a debit stays a debit, a credit a credit — whatever the account's type).
# Per record (remittance, payment, trade), splits on the same line apply in creation order and together never take
# more than the record's line: the rest is capped and reported as a misfit (E82). A record whose line is zero or
# negative takes no split (E83: a distribution whose "other deductions" are negative).
#
# Queries: one per part that has splits (none when the fund has no splits), fund-scoped, plucking only the ids, dates,
# amounts and the JSON values the splits read (json_extract — MySQL and SQLite) — never whole rows (CLAUDE.md).
#
#   FundLedgerSplitter.new(context, from:, to:).carves  → [Carve]
#   .misfits → [{ split:, key:, cents: }]   amounts that didn't fit their line
# Worked examples H30–H33, E82, E83 — openspec/changes/fund-ledger-derived/business-rules.md#7-splits-and-event-checks--phase-6
class FundLedgerSplitter
  # key: the transaction (FundLedgerLegs::Txn#key); parent_kind / parent_delta: the split line's system account and
  # its change (natural sign); account_id / amount_cents: the split's account and what it takes (natural sign)
  Carve = Struct.new(:key, :date, :split, :parent_kind, :parent_delta, :account_id, :amount_cents, keyword_init: true)

  # Where each fee type's per-record amounts are kept: the fee audit CapHive writes when it computes the fees
  FEE_AUDIT_KEYS = { "CapitalRemittance" => "other_fees_audit", "CapitalDistributionPayment" => "ae_audit" }.freeze

  attr_reader :misfits

  def initialize(context, from:, to:)
    @context = context
    @fund = context.fund
    @from = from
    @to = to
    @misfits = []
  end

  def splits
    @splits ||= FundLedgerSplit.where(fund_id: @fund.id).includes(:account).order(:id).to_a
  end

  def carves
    @carves ||= splits.group_by(&:part).flat_map { |part, list| carves_for(part, list) }
  end

  # Natural-sign amount the split's account takes for a line moving `cents` (line magnitude): same direction as the
  # line (FundLedgerLegs.debit?), signed by the account's type
  def self.target_amount(part, account_type, cents)
    info = FundLedgerSplit.part_info(part)
    line_type = FundLedgerSystemAccount.required_type(info[:kind])
    line_debit = FundLedgerLegs.debit?(line_type, info[:sign])
    line_debit == FundLedgerLegs::DEBIT_TYPES.include?(account_type) ? cents : -cents
  end

  private

  # Per record: its line's magnitude, then each split's take (capped), summed per transaction and split
  def carves_for(part, list)
    info = FundLedgerSplit.part_info(part)
    taken = Hash.new { |h, k| h[k] = 0.to_d }
    dates = {}
    records(part, list).each do |key, date, line_cents, values|
      dates[key] = date
      remaining = line_cents
      list.each do |split|
        want = amount(split, values, line_cents)
        next if want.nil? || want.zero?

        # E83: nothing to split on a zero or negative line; E82: never more than what is left of it
        take = remaining.positive? && want.positive? ? [want, remaining].min : 0.to_d
        @misfits << { split:, key:, cents: want - take } if want > take
        remaining -= take
        taken[[key, split]] += take unless take.zero?
      end
    end
    taken.map do |(key, split), cents|
      Carve.new(key:, date: dates[key], split:, parent_kind: info[:kind], parent_delta: -info[:sign] * cents,
                account_id: split.financial_statement_account_id,
                amount_cents: self.class.target_amount(part, split.account.account_type, cents))
    end
  end

  # How much one record's line this split wants (line magnitude, cents)
  def amount(split, values, line_cents)
    case split.basis
    when "fee" then fee_cents(values[audit_key(split.part)], split.name, split.info[:fee_type])
    when "amount" then number_cents(values[split.name])
    # A choice field moves the whole line of a record with that value
    else matches?(values[split.name], split.value) ? line_cents : nil
    end
  end

  # [[transaction key, date, line magnitude (cents), { json key => raw value }]] for the part's records in the period
  def records(part, list)
    info = FundLedgerSplit.part_info(part)
    keys = list.map { |s| s.basis == "fee" ? audit_key(part) : s.name }.uniq
    case info[:record]
    when "CapitalRemittance" then remittance_rows(keys)
    when "CapitalDistributionPayment" then payment_rows(part, keys)
    else trade_rows(part, keys)
    end
  end

  # Calls recipe's records: remittances of live calls due in the period (E79)
  def remittance_rows(keys)
    scope = CapitalRemittance.joins(:capital_call).where(fund_id: @fund.id, capital_calls: { deleted_at: nil, due_date: @from..@to })
    scope.pluck(Arel.sql("capital_calls.id"), Arel.sql("capital_calls.due_date"), Arel.sql("capital_remittances.other_fee_cents"),
                *json_nodes("capital_remittances", keys)).map do |id, due, other, *raw|
      ["capital_call:#{id}", due, other.to_d, keys.zip(raw).to_h]
    end
  end

  # Distributions recipe's records: completed payments in the period (E38)
  def payment_rows(part, keys)
    scope = CapitalDistributionPayment.joins(:capital_distribution)
                                      .where(fund_id: @fund.id, completed: true, payment_date: @from..@to, capital_distributions: { deleted_at: nil })
    cols = %w[gross_payable_cents net_payable_cents tax_with_fees_cents reinvestment_with_fees_cents].map { |c| Arel.sql("capital_distribution_payments.#{c}") }
    scope.pluck(Arel.sql("capital_distributions.id"), Arel.sql("capital_distribution_payments.payment_date"), *cols,
                *json_nodes("capital_distribution_payments", keys)).map do |id, date, gross, net, tax, reinvested, *raw|
      line = case part
             when "distribution_gross" then gross.to_d
             when "distribution_tax" then tax.to_d
             else gross.to_d - net.to_d - tax.to_d - reinvested.to_d
             end
      ["distribution:#{id}:#{date.iso8601}", date, line, keys.zip(raw).to_h]
    end
  end

  # Trades recipe's records: buys or sales in the period, never a stock conversion's new row (E80)
  def trade_rows(part, keys)
    scope = PortfolioInvestment.where(fund_id: @fund.id, investment_date: @from..@to, conversion_date: nil)
    scope = part == "purchase_bank" ? scope.where("portfolio_investments.quantity > 0") : scope.where("portfolio_investments.quantity < 0")
    scope.pluck(:id, :investment_date, :amount_cents, *json_nodes("portfolio_investments", keys)).map do |id, date, amount, *raw|
      ["trade:#{id}", date, amount.to_d, keys.zip(raw).to_h]
    end
  end

  def audit_key(part) = FEE_AUDIT_KEYS.fetch(FundLedgerSplit.part_info(part)[:record])

  # json_extract(table.json_fields, '$."key"') — the key is a custom field name (\w+, validated) or a fixed audit key,
  # passed as a quoted literal (never interpolated into SQL)
  def json_nodes(table, keys)
    keys.map do |key|
      Arel::Nodes::NamedFunction.new("json_extract", [Arel::Table.new(table)[:json_fields], Arel::Nodes.build_quoted("$.\"#{key}\"")])
    end
  end

  # MySQL returns JSON text ("\"₹1,000\"", "[[…]]"), SQLite the bare value: both become Ruby values
  def json_value(raw)
    return raw unless raw.is_a?(String)

    JSON.parse(raw)
  rescue JSON::ParserError
    raw
  end

  # A fee's amount on one record: the sum of its audit rows ([name, date, cents(, fee type)]) with that name
  def fee_cents(raw, name, fee_type)
    rows = json_value(raw)
    return nil unless rows.is_a?(Array)

    # The audit is a list per fee of [name, date, cents, …] rows
    rows = rows.flat_map { |r| r.is_a?(Array) && r.first.is_a?(Array) ? r : [r] }
    rows.sum(0.to_d) do |row|
      next 0.to_d unless row.is_a?(Array) && row[0].to_s.strip.casecmp?(name)
      next 0.to_d if row[3] && row[3] != fee_type

      row[2].to_d
    end
  end

  # A number custom field, in the fund's currency units ("₹1,30,000.00", "1300", "(500)") → cents; nil when blank
  # or not a number
  def number_cents(raw)
    value = json_value(raw)
    return value.to_d * 100 if value.is_a?(Numeric)
    return nil unless value.is_a?(String)

    text = value.strip
    # Keep digits and the decimal point; a leading "Rs." / "." isn't part of the number
    digits = text.gsub(/[^0-9.]/, "").sub(/\A\.+/, "")
    return nil if digits.empty? || digits.count(".") > 1

    cents = BigDecimal(digits) * 100
    text.start_with?("(", "-") || text.include?("-") ? -cents : cents
  end

  def matches?(raw, value)
    json_value(raw).to_s.strip.casecmp?(value.to_s)
  end
end
