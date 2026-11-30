# fund-ledger-simplify K8 (mocks/simplify 03, 06, 08): the ONE lines component — an account's ledger (account page, trace
# panel, All transactions filtered to an account) and the every-transaction list — share these helpers and the partial
# fund_ledger_transactions/_lines. Columns everywhere: Date · Particulars · Type · No. · Debit · Credit · Balance.
#
# A line item is one transaction as one account sees it (LineItem below), built either from day-book rows
# (FundLedgerDayBook::Row — the account page and All transactions) or from drill-down legs (FundLedgerLegs::Leg — the
# trace panel, whose total must be the statement's figure, so it keeps the legs' "rest" line).
#
# Sources, with one icon and theme colour each (the same on every screen, mocks/simplify README §2):
#   records (calls, collections, distributions, trades) · uploads · journals · other (valuations, running totals)
module FundLedgerLinesHelper
  # source group => [icon, theme colour, label]
  FL_LINE_SOURCES = {
    records: ["ti-building-bank", "info", "CapHive records"],
    uploads: %w[ti-upload secondary Uploads],
    journals: %w[ti-notebook success Journals],
    other: ["ti-chart-line", "secondary", "Valuations and other changes"]
  }.freeze

  # One transaction as one account sees it. natural_cents: the account's own amount in its natural sign (asset up = +);
  # particulars: the accounts on the other side; what: the record's label (HTML, linked); type: the event or voucher
  # type ("Collection", "Payment"); no: the number column (HTML); both_sides: a path to the whole transaction, or nil;
  # reason: why the line is there, in the recipe's words (FundLedgerExplainHelper#fl_line_reason, Layer 1)
  LineItem = Struct.new(:key, :date, :group, :type, :particulars, :what, :no, :natural_cents, :both_sides, :reason, keyword_init: true)

  # The India site shows balances with Dr / Cr (Tally); the US site with +/− as the statements print them (K10)
  def fl_india_site? = FundLedgerTerms.locale == :en

  # An account's balance (natural sign) as the site writes it: "₹2,30,71,000.00 Dr" in India, "₹2,30,71,000.00" or
  # "(₹5,000.00)" in the US. A zero balance has no Dr / Cr
  def fl_balance(cents, account, fund)
    cents = cents.to_d
    return fs_amount(cents, fund, decimals: 2) unless fl_india_site?
    return fs_amount(0, fund, decimals: 2) if cents.abs < 1

    side = FundLedgerLegs.debit?(account.account_type, cents) ? "Dr" : "Cr"
    "#{fs_amount(cents.abs, fund, decimals: 2)} #{side}"
  end

  # The source group of a transaction kind (FundLedgerLegs::Txn#kind, or a key's prefix for legs)
  def fl_line_group(kind)
    case kind.to_s
    when "capital_call", "collection", "distribution", "trade" then :records
    when "entries", "entry" then :uploads
    when "journal" then :journals
    else :other
    end
  end

  # The source's icon square (the same as the Accounts page's "Filled by" icons)
  def fl_line_source_icon(group, size: 22)
    icon, tint, label = FL_LINE_SOURCES.fetch(group)
    tag.span(fl_icon_square(icon, tint, size:), title: label, data: { bs_toggle: "tooltip" })
  end

  # The Type column: the event a record made, or the journal's voucher type (one query per page for the journals' kinds)
  def fl_line_type(txn_kind, label, source, opening_id, journal_kinds)
    case txn_kind.to_s
    when "capital_call" then "Capital call"
    when "collection" then "Collection"
    when "distribution" then "Distribution"
    when "trade" then label.to_s.start_with?("Sale") ? "Sale" : "Purchase"
    when "entries", "entry" then "Upload"
    when "journal"
      id = Array(source).last
      id == opening_id ? "Opening balances" : (FundLedgerJournal::KINDS[journal_kinds[id]] || fl_t(:journal))
    when "valuation" then "Valuation"
    else "Other changes"
    end
  end

  # The No. column: the journal number, or a short link to the record it came from (uploads: the entry type)
  def fl_line_no(txn_kind, source)
    kind, id, name = Array(source)
    case kind
    when :journal then link_to(id, fund_ledger_journal_path(id), target: "_top", title: "Open the #{fl_t(:journal).downcase}", data: { bs_toggle: "tooltip" })
    when :capital_call then link_to("Call", capital_call_path(id), target: "_top", title: txn_kind.to_s == "collection" ? "The call these payments are for" : "Open the call", data: { bs_toggle: "tooltip" })
    when :capital_distribution then link_to("Dist.", capital_distribution_path(id), target: "_top", title: "Open the distribution", data: { bs_toggle: "tooltip" })
    when :portfolio_investment then link_to("##{id}", portfolio_investment_path(id), target: "_top", title: "Open the portfolio investment", data: { bs_toggle: "tooltip" })
    when :entries then tag.span("Entry", class: "text-muted", title: "Uploaded account entry: #{id} · #{name}", data: { bs_toggle: "tooltip" })
    else tag.span("—", class: "text-muted")
    end
  end

  # The approved journals' kinds on these transactions (id => kind), in one query
  def fl_line_journal_kinds(sources)
    ids = sources.filter_map { |kind, id| id if kind == :journal }.uniq
    ids.empty? ? {} : FundLedgerJournal.where(id: ids).pluck(:id, :kind).to_h
  end

  # Line items from day-book rows, for one account (the account page, All transactions filtered to an account).
  # both_sides: a lambda txn_key → path (the Day book's "Both sides"), or nil
  def fl_line_items_from_rows(rows, account, opening_id, both_sides: nil)
    kinds = fl_line_journal_kinds(rows.map { |r| r.txn.source })
    # Layer 1: the account's job and the page's journal approvers, read once for every row
    job = fl_explain_jobs(account.fund_id)[account.id]
    approvers = fl_explain_journal_approvers(rows.map { |r| r.txn.source })
    rows.map do |row|
      txn = row.txn
      natural = row.natural_for(account.id)
      note = row.lines.find { |e| e.account.id == account.id }&.note
      adjusted = fl_explain_adjusted_parts(row.lines, account.fund_id)
      LineItem.new(key: txn.key, date: txn.date, group: fl_line_group(txn.kind),
                   type: fl_line_type(txn.kind, txn.label, txn.source, opening_id, kinds),
                   particulars: row.other_side(account.id), what: fl_source_link(txn.label, txn.source, fund_id: account.fund_id, date: txn.date),
                   no: fl_line_no(txn.kind, txn.source), natural_cents: natural,
                   both_sides: (both_sides.call(txn) if both_sides && txn.kind != "valuation"),
                   reason: fl_line_reason(txn_kind: txn.kind, label: txn.label, source: txn.source, natural_cents: natural, note:, job:,
                                          adjusted:, approvers:, opening_id:))
    end
  end

  # Line items from drill-down legs (the trace panel). other_sides: txn key → account names (FundLedgerLegs#other_sides).
  # The legs' "rest" line (valuations, running totals: no key) becomes one "Other changes" item so the total is the figure
  def fl_line_items_from_legs(legs, other_sides, opening_id, fund, account: nil)
    kinds = fl_line_journal_kinds(legs.map(&:source))
    # Layer 1: the account's job and the journals' approvers, read once
    job = account && fl_explain_jobs(fund.id)[account.id]
    approvers = fl_explain_journal_approvers(legs.map(&:source))
    legs.map do |leg|
      txn_kind = leg.key ? FundLedgerDayBook.kind_for_key(leg.key) : nil
      both = (fund_ledger_transactions_path(fund_id: fund.id, txn: leg.key, from: leg.date.iso8601, to: leg.date.iso8601) if leg.key)
      reason = if leg.key
                 fl_line_reason(txn_kind:, label: leg.label, source: leg.source, natural_cents: leg.amount_cents,
                                note: fl_leg_note(leg.label, txn_kind), job:, approvers:, opening_id:)
               end
      LineItem.new(key: leg.key, date: leg.date, group: fl_line_group(txn_kind),
                   type: fl_line_type(txn_kind, leg.label, leg.source, opening_id, kinds),
                   particulars: Array(other_sides[leg.key]), what: fl_source_link(leg.label, leg.source, fund_id: fund.id, date: leg.date),
                   no: fl_line_no(txn_kind, leg.source), natural_cents: leg.amount_cents, both_sides: both, reason:)
    end
  end

  # A drill-down leg's note, read back from the "(…)" its label ends with (FundLedgerLegs names the line that way): a
  # distribution part ("paid (net)"), an upload's other side ("…, settles here"), or a split's rule ("Other Fees fee …")
  def fl_leg_note(label, txn_kind)
    suffix = label.to_s[/\(([^()]*(?:\([^()]*\))?[^()]*)\)\z/, 1]
    return nil if suffix.blank?
    return suffix if FundLedgerLegs::DISTRIBUTION_PARTS.value?(suffix)
    return "offset account" if suffix.end_with?("settles here")

    "split: #{suffix}" if %w[capital_call distribution trade].include?(txn_kind.to_s)
  end

  # The trace panel's drill path: the statement, the account's group, the account — Tally's groups on the India site
  # (worked out from the account's type and system job, no stored group), the statements' sections on the US site
  def fl_account_drill_path(account, kind)
    statement = account.behaviour == "movement" ? "Profit & Loss" : "Balance Sheet"
    # One grouping for the whole ledger: the Accounts page's sections (FundLedgerAccountsHelper#fla_group, D6)
    group = fla_groups.to_h[fla_group(account, kind.to_s)]
    [statement, group, account.name]
  end

  # Subtotals by source over the items (natural sign), in the order of FL_LINE_SOURCES; groups with no items left out
  def fl_line_subtotals(items)
    FL_LINE_SOURCES.keys.filter_map do |group|
      mine = items.select { |i| i.group == group }
      [group, mine.sum(&:natural_cents)] if mine.any?
    end
  end

  # The opening balance an account's ledger starts from, for its period: a Balance Sheet account's balance the day
  # before From (since the ledger start date); a P&L account's year to date (it starts again each financial year).
  # day_book: a FundLedgerDayBook over the dates before From (nil when From is the ledger start date's eve)
  def fl_ledger_opening(account, day_book)
    day_book ? day_book.balance(account.id) : 0
  end

  # The account's periods for the Ledger tab's chooser: the fund's statement sets since the ledger start date (newest
  # first) as [label, start, end], plus "Since the ledger start date" (or, ledger off, every statement set)
  def fl_account_periods(fund, setting)
    sets = FinancialStatement.where(fund_id: fund.id).order(end_date: :desc, start_date: :desc).pluck(:start_date, :end_date)
    sets = sets.select { |from, _to| from >= setting.go_live_date } if setting&.active?
    periods = sets.map { |from, to| ["#{l(from)} – #{l(to)}", from, to] }
    periods << ["Since the #{fl_t(:ledger_start).downcase} (#{l(setting.go_live_date)})", setting.go_live_eve, Time.zone.today] if setting&.active?
    periods
  end

  # Ledger off: the fund-level entries the account's mapping rules send here in the period (exact name beats any name,
  # as in the calculator) — only the columns shown (CLAUDE.md large-table hygiene)
  def fl_account_mapped_entries(account, from, to)
    rules = FinancialStatementMappingRule.where(fund_id: account.fund_id).to_a
    exact = rules.reject { |r| r.name.blank? }.index_by { |r| [r.entry_type, r.name] }
    any_name = rules.select { |r| r.name.blank? }.index_by(&:entry_type)
    types = rules.select { |r| r.financial_statement_account_id == account.id }.map(&:entry_type).uniq
    return [] if types.empty?

    AccountEntry.where(fund_id: account.fund_id, capital_commitment_id: nil, deleted_at: nil, entry_type: types, reporting_date: from..to)
                .order(:reporting_date, :id).limit(500)
                .pluck(:id, :reporting_date, :entry_type, :name, :amount_cents, :cumulative)
                .select { |_id, _date, type, name, *| (exact[[type, name]] || any_name[type])&.financial_statement_account_id == account.id }
  end
end
