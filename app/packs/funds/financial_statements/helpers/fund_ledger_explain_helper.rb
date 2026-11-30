# fund-ledger-simplify — "how was this worked out?" for the ledger's lines (option B, two layers):
#
#   Layer 1 (always on): a short reason under every line, in the words How CapHive records events already uses
#     (FundLedgerHelper::LEDGER_EVENTS "by" texts) and the existing leg notes ("split: …", "offset account"): e.g.
#     Drawdown receivable "up by the amount called, and Other Fees". No new vocabulary.
#   Layer 2 (on request): a panel per transaction (FundLedgerTransactionsController#explain, a lazy turbo frame) with five
#     steps filled with the transaction's own figures: 1 the record, 2 the date, 3 the fixed recipe, 4 your accounts,
#     5 your adjustments, then the balanced lines. Its record queries run for ONE transaction, only when the panel opens.
module FundLedgerExplainHelper
  # A transaction kind (FundLedgerLegs::Txn#kind) → the LEDGER_EVENTS card that explains it (trades by their label)
  def fl_explain_event_key(txn_kind, label)
    case txn_kind.to_s
    when "capital_call" then "call"
    when "collection" then "collection"
    when "distribution" then "distribution"
    when "trade" then label.to_s.start_with?("Sale") ? "sale" : "purchase"
    when "entries", "entry" then "entry"
    when "journal" then "journal"
    when "valuation" then "valuation"
    end
  end

  # The LEDGER_EVENTS card for a key
  def fl_explain_event(key) = FundLedgerHelper::LEDGER_EVENTS.find { |e| e[:key] == key }

  # { account_id => system account kind } — which job each account does (one query, once per request)
  def fl_explain_jobs(fund)
    fund_id = fund.respond_to?(:id) ? fund.id : fund
    @fl_explain_jobs ||= {}
    @fl_explain_jobs[fund_id] ||= FundLedgerSystemAccount.where(fund_id:).pluck(:financial_statement_account_id, :kind).to_h
  end

  # { split rule label => the recipe line (part) it splits } for the fund's adjustments (one small query, once per request)
  def fl_explain_split_parts(fund)
    fund_id = fund.respond_to?(:id) ? fund.id : fund
    @fl_explain_split_parts ||= {}
    @fl_explain_split_parts[fund_id] ||= FundLedgerSplit.where(fund_id:).to_h { |split| [split.rule_label, split.part] }
  end

  # The recipe lines (parts) an adjustment shrank in one transaction, read from its "split: <rule>" lines
  def fl_explain_adjusted_parts(lines, fund)
    parts = fl_explain_split_parts(fund)
    lines.filter_map { |line| parts[line.note.to_s.delete_prefix("split: ")] if line.note.to_s.start_with?("split: ") }
  end

  # { journal id => approver's name } for the journals among these transaction sources (one query for the page)
  def fl_explain_journal_approvers(sources)
    ids = sources.filter_map { |kind, id| id if kind == :journal }.uniq
    return {} if ids.empty?

    FundLedgerJournal.where(id: ids).joins(:approved_by).pluck(:id, "users.first_name", "users.last_name")
                     .to_h { |id, first, last| [id, [first, last].compact_blank.join(" ")] }
  end

  # Layer 1 — why one line is there, in the recipe's words. note: the line's note ("split: …", "offset account", "other
  # fees", a distribution part), job: the system account the line's account does (nil for the fund's own accounts),
  # adjusted: the recipe lines (parts) a split shrank in this transaction — that line says part of it moved;
  # approvers: fl_explain_journal_approvers
  def fl_line_reason(txn_kind:, label:, source:, natural_cents:, note:, job:, adjusted: [], approvers: {}, opening_id: nil)
    dir = natural_cents.to_d.negative? ? "down" : "up"
    note = note.to_s
    # A split's own line: the adjustment moved this part here (the fund's rule, not the fixed recipe)
    return "#{dir} — your adjustment moves it here (#{note.delete_prefix('split: ')})" if note.start_with?("split: ")

    case txn_kind.to_s
    when "entries", "entry"
      _kind, type, name = Array(source)
      # The uploaded account's line, then its other side
      return "#{dir} by the same amount, on its #{fl_t(:offset_account).downcase}" if note == "offset account"

      "#{dir} by the entry's amount — mapping rule #{type} · #{name}"
    when "journal"
      id = Array(source).last
      typed = id == opening_id ? "as typed in the opening balances" : "as typed in #{fl_t(:journal_abbr)} ##{id}"
      approvers[id] ? "#{typed}, approved by #{approvers[id]}" : typed
    else
      event = fl_explain_event(fl_explain_event_key(txn_kind, label))
      line = event && event[:lines].find { |kind, *_rest| kind == job }
      return nil unless line

      by = line[2]
      # The line a split shrank keeps the recipe's words and says part of it moved
      by += ", less what your adjustment moves out" if line[3].present? && Array(adjusted).include?(line[3])
      "#{dir} by #{by}"
    end
  end

  # A muted one-line reason under an account (Layer 1), with the direction as an arrow
  def fl_line_reason_tag(reason)
    return if reason.blank?

    icon = if reason.start_with?("down") then "ti-arrow-down"
           elsif reason.start_with?("up") then "ti-arrow-up"
           else "ti-pencil"
           end
    tag.div(safe_join([tag.i(class: "ti #{icon}"), " ", reason]), class: "small text-muted fl-line-reason")
  end

  # Layer 2, step 1 — the record behind a transaction, read for this ONE transaction (only the columns shown).
  # Returns { title:, link:, rows: [[label, value]], table: { head: [...], rows: [[...]] } or nil, note: }
  def fl_explain_record(txn, fund)
    kind, id, extra = Array(txn.source)
    case txn.kind
    when "capital_call" then fl_explain_call(fund, id)
    when "collection" then fl_explain_collection(fund, id, txn.date)
    when "distribution" then fl_explain_distribution(fund, id, txn.date)
    when "trade" then fl_explain_trade(fund, id)
    when "entries" then fl_explain_entry(txn, fund, id, extra)
    when "journal" then fl_explain_journal(fund, id)
    when "valuation"
      { title: txn.label, rows: [["What it is", "The holdings' fair value minus their remaining cost, compared with the day before the period. Valuations aren't itemised one by one."]] }
    else { title: txn.label, rows: [["Source", kind.to_s.humanize]] }
    end
  end

  private

  # Other Fees by fee name, from the records' audit rows ([[["Stamp Duty", date, cents]], …]) — json_fields plucked for one record
  def fl_explain_fee_names(json_rows, key)
    json_rows.each_with_object(Hash.new(0.to_d)) do |json, totals|
      Array((json || {})[key]).each do |group|
        Array(group).each { |fee_name, _date, cents, *| totals[fee_name.to_s] += cents.to_d }
      end
    end
  end

  # A call: the amount called and its Other Fees, by fee name and by investor (the remittances of this one call)
  def fl_explain_call(fund, id)
    call = CapitalCall.where(fund_id: fund.id).find(id)
    remittances = CapitalRemittance.where(capital_call_id: call.id, deleted_at: nil).order(:investor_name)
                                   .pluck(:investor_name, :call_amount_cents, :other_fee_cents, :json_fields)
    fees = fl_explain_fee_names(remittances.map(&:last), "other_fees_audit")
    called = remittances.sum { |r| r[1].to_d }
    other = remittances.sum { |r| r[2].to_d }
    rows = [["Due date", l(call.due_date)], ["Called", fs_amount(called, fund, decimals: 2)],
            ["Other Fees on top", fs_amount(other, fund, decimals: 2)]]
    fees.each { |fee_name, cents| rows << ["· #{fee_name}", fs_amount(cents, fund, decimals: 2)] }
    rows << ["Owed by investors", fs_amount(called + other, fund, decimals: 2)]
    # Per investor while the list is short; a big call shows the totals only
    table = if remittances.size <= 25
              { head: ["Investor", "Called", "Other Fees"],
                rows: remittances.map do |name, call_cents, other_cents, json|
                  names = fl_explain_fee_names([json], "other_fees_audit").map { |n, c| "#{n} #{fs_amount(c, fund, decimals: 2)}" }.join(", ")
                  [name, fs_amount(call_cents.to_d, fund, decimals: 2),
                   other_cents.to_d.zero? ? "—" : "#{fs_amount(other_cents.to_d, fund, decimals: 2)}#{" (#{names})" if names.present?}"]
                end }
            end
    { title: "Capital call — #{call.name}", link: capital_call_path(call), rows:, table:,
      note: ("#{remittances.size} remittances: totals only" if table.nil?) }
  end

  # Investor payments against one call on one date
  def fl_explain_collection(fund, call_id, date)
    call = CapitalCall.where(fund_id: fund.id).find(call_id)
    paid = CapitalRemittancePayment.joins(:capital_remittance)
                                   .where(fund_id: fund.id, payment_date: date, capital_remittances: { capital_call_id: call.id, deleted_at: nil })
                                   .group("capital_remittances.investor_name").sum(:amount_cents)
    rows = [["Call", call.name], ["Paid on", l(date)], ["Paid", fs_amount(paid.values.sum.to_d, fund, decimals: 2)]]
    table = ({ head: %w[Investor Paid], rows: paid.sort.map { |name, cents| [name, fs_amount(cents.to_d, fund, decimals: 2)] } } if paid.size <= 25)
    { title: "Collections — #{call.name}", link: capital_call_path(call), rows:, table: }
  end

  # One distribution's completed payments on one date: gross, tax, reinvested, net and the rest deducted, by fee name
  def fl_explain_distribution(fund, dist_id, date)
    dist = CapitalDistribution.where(fund_id: fund.id).find(dist_id)
    payments = CapitalDistributionPayment.where(capital_distribution_id: dist.id, completed: true, payment_date: date, deleted_at: nil)
                                         .order(:investor_name)
                                         .pluck(:investor_name, :gross_payable_cents, :tax_with_fees_cents, :reinvestment_with_fees_cents,
                                                :net_payable_cents, :json_fields)
    gross, tax, reinvested, net = (1..4).map { |i| payments.sum { |p| p[i].to_d } }
    deducted = gross - tax - reinvested - net
    rows = [["Paid on", l(date)], ["Gross", fs_amount(gross, fund, decimals: 2)], ["Tax withheld", fs_amount(tax, fund, decimals: 2)],
            ["Reinvested", fs_amount(reinvested, fund, decimals: 2)], ["Paid (net)", fs_amount(net, fund, decimals: 2)],
            ["Everything else deducted", fs_amount(deducted, fund, decimals: 2)]]
    fl_explain_fee_names(payments.map(&:last), "ae_audit").each { |fee_name, cents| rows << ["· #{fee_name}", fs_amount(cents, fund, decimals: 2)] }
    table = if payments.size <= 25
              { head: %w[Investor Gross Tax Reinvested Net],
                rows: payments.map { |p| [p[0], *p[1..4].map { |c| fs_amount(c.to_d, fund, decimals: 2) }] } }
            end
    { title: "Distribution — #{dist.title}", link: capital_distribution_path(dist), rows:, table: }
  end

  # A purchase or sale: the amount, and for a sale the cost of what was sold
  def fl_explain_trade(fund, id)
    pi = PortfolioInvestment.where(fund_id: fund.id).includes(:portfolio_company).find(id)
    buy = pi.quantity.to_d.positive?
    rows = [["Date", l(pi.investment_date)], ["Company", pi.portfolio_company&.investor_name], ["Quantity", pi.quantity.to_d.abs.to_s]]
    if buy
      rows << ["Cost", fs_amount(pi.amount_cents.to_d, fund, decimals: 2)]
    else
      cost = pi.cost_of_sold_cents.to_d.abs
      rows += [["Proceeds", fs_amount(pi.amount_cents.to_d, fund, decimals: 2)], ["Cost of what was sold", fs_amount(cost, fund, decimals: 2)],
               ["Realised gain", fs_amount(pi.amount_cents.to_d - cost, fund, decimals: 2)]]
    end
    { title: "#{buy ? 'Purchase' : 'Sale'} — #{pi.portfolio_company&.investor_name}", link: portfolio_investment_path(pi), rows: }
  end

  # An uploaded entry (grouped by type, name and date): the mapping rule that places it, and its account's offset account.
  # The transaction is a SUM of entries (FundLedgerLegs#entry_transactions), so there is no single record to open: the
  # title links to the Account Entries search for exactly the rows summed — same type, name and date, fund-level
  # (no commitment), not cumulative (false or blank) — as FundLedgerLegs#entries reads them
  def fl_explain_entry(txn, fund, type, name)
    mapped = txn.lines.find { |line| line.note.blank? }
    offset = txn.lines.find { |line| line.note == "offset account" }
    accounts = FinancialStatementAccount.where(id: txn.lines.map(&:account_id)).pluck(:id, :name).to_h
    rows = [["Uploaded entry", "#{type} · #{name}"], ["Dated", l(txn.date)],
            ["Mapping rule", "#{type} · #{name} → #{accounts[mapped&.account_id]}"],
            [fl_t(:offset_account), offset ? accounts[offset.account_id] : "none set: this entry has one side only"]]
    # The entries the line adds up, as a button of its own (the title link alone was easy to miss), opening in a new window
    # so the ledger stays where it was. One COUNT for this one transaction, only when the panel opens; same rows as
    # FundLedgerLegs#entries (deleted ones dropped by the default scope)
    path = fl_explain_entry_search_path(fund, type, name, txn.date)
    count = AccountEntry.where(fund_id: fund.id, capital_commitment_id: nil, cumulative: [false, nil],
                               entry_type: type, name:, reporting_date: txn.date).count
    rows << ["Account entries", link_to(safe_join([tag.i(class: "ti ti-external-link"), " View #{pluralize(count, 'entry')}"]), path,
                                        target: "_blank", rel: "noopener", id: "fl_explain_entries_link",
                                        class: "btn btn-sm btn-outline-primary py-0")]
    { title: txn.label, rows:, link: path }
  end

  # The Account Entries list, searched (Ransack) for the entries one ledger transaction sums
  def fl_explain_entry_search_path(fund, type, name, date)
    q = { entry_type_eq: type, name_eq: name, reporting_date_eq: date.iso8601, capital_commitment_id_null: 1,
          # Not cumulative: false or blank (a plain cumulative_false would drop the blank ones the ledger counts)
          g: { "0" => { m: "or", cumulative_false: 1, cumulative_null: 1 } } }
    account_entries_path(fund_id: fund.id, q:)
  end

  # A journal: its type, who prepared and approved it, and its attachments
  def fl_explain_journal(fund, id)
    journal = FundLedgerJournal.where(fund_id: fund.id).includes(:approved_by).find(id)
    maker_ids = ApprovalMaker.where(approvable_type: FundLedgerJournal.polymorphic_name, approvable_id: journal.id).distinct.pluck(:user_id)
    makers = User.with_deleted.where(id: maker_ids).map(&:full_name).to_sentence
    rows = [["Type", journal.kind_label], ["Date", l(journal.journal_date)], ["Narration", journal.description],
            ["Prepared by", makers.presence || "not recorded"],
            ["Approved by", journal.approved_by ? "#{journal.approved_by.full_name}#{", #{l(journal.approved_at.to_date)}" if journal.approved_at}" : "—"],
            ["Attachments", journal.documents.count.to_s]]
    { title: "#{fl_t(:journal_abbr)} ##{journal.id} — #{journal.description}", link: fund_ledger_journal_path(journal), rows: }
  end
end
