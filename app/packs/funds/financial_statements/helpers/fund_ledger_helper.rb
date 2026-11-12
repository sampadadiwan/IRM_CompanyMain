# Presentation for the fund ledger screens (openspec/changes/fund-ledger-derived, mocks/polish_*.html, 2026-11-11):
# icons, help text and "what happens next" lines. Pure view helpers — no queries except where noted.
module FundLedgerHelper
  # kind => [icon, theme colour]: assets info, partners' capital success, liabilities and gains secondary
  SYSTEM_ACCOUNT_ICONS = {
    "bank" => %w[ti-building-bank info], "drawdown_receivable" => %w[ti-receipt info],
    "investments_cost" => %w[ti-briefcase info], "fv_adjustment" => %w[ti-chart-line info],
    "contributions" => %w[ti-user-plus success], "distributions" => %w[ti-arrow-back-up success],
    "tds_payable" => %w[ti-receipt-tax secondary], "fee_payable" => %w[ti-file-invoice secondary],
    "realised_gain" => %w[ti-trending-up secondary], "unrealised_gain" => %w[ti-chart-arrows secondary]
  }.freeze

  # kind => what CapHive writes to that system account: [[icon, text], …] (system account form's help card)
  SYSTEM_ACCOUNT_WRITES = {
    "bank" => [["ti-cash text-success", "Collections from investors (+)"], ["ti-arrow-back-up text-danger", "Distributions paid, net of tax (−)"],
               ["ti-briefcase text-muted", "Portfolio purchases (−) and sales (+)"],
               ["ti-arrows-exchange text-muted", "Every expense or income that settles against the Bank"],
               ["ti-notebook text-muted", "Approved journal lines on it (e.g. fees paid)"]],
    "drawdown_receivable" => [["ti-file-invoice text-success", "Capital called from investors (+)"], ["ti-cash text-danger", "Collections against those calls (−)"]],
    "investments_cost" => [["ti-shopping-cart text-success", "Cost of portfolio purchases (+)"], ["ti-tag text-danger", "Cost of what was sold (−)"]],
    "fv_adjustment" => [["ti-chart-line text-muted", "Fair value of the holdings minus their cost, from valuations"],
                        ["ti-tag text-danger", "The paper gain of holdings sold, moved out (−)"]],
    "contributions" => [["ti-file-invoice text-success", "Capital called from investors (+)"], ["ti-refresh text-success", "Reinvested distributions (+)"]],
    "distributions" => [["ti-arrow-back-up text-danger", "Distributions to investors, gross of tax withheld (−)"]],
    "tds_payable" => [["ti-receipt-tax text-success", "Tax withheld from distributions (+)"], ["ti-notebook text-danger", "TDS deposited, by manual journal (−)"]],
    "fee_payable" => [["ti-file-invoice text-success", "Fees owed to the manager, and other deductions from distributions (+)"],
                      ["ti-notebook text-danger", "Fees paid, by manual journal (−)"]],
    "realised_gain" => [["ti-trending-up text-success", "Sale proceeds minus the cost of what was sold"]],
    "unrealised_gain" => [["ti-chart-arrows text-muted", "Change in fair value minus cost of the holdings still held"]]
  }.freeze

  JOURNAL_KIND_ICONS = { "opening" => "ti-flag", "payment" => "ti-cash", "adjustment" => "ti-adjustments", "reversal" => "ti-arrow-back-up" }.freeze

  # The help line under the journal form's Kind field
  JOURNAL_KIND_HELP = "Payment: a bill or tax paid (the management fee, a TDS deposit) · Adjustment: a correction, e.g. the " \
                      "auditor's · Opening balance: once per fund, the audited Balance Sheet on the day before go-live".freeze

  # An icon in a small tinted square (theme colours only: success | info | danger | secondary)
  def fl_icon_square(icon, tint)
    tag.span(tag.i(class: "ti #{icon}"), class: "d-inline-flex align-items-center justify-content-center rounded-2 flex-shrink-0 bg-#{tint}-subtle text-#{tint}",
                                         style: "width: 28px; height: 28px;")
  end

  # A system account's icon, e.g. the Bank's building on light blue
  def fl_system_account_icon(kind)
    fl_icon_square(*SYSTEM_ACCOUNT_ICONS.fetch(kind.to_s, %w[ti-link secondary]))
  end

  # The "Create account" popup on the Ledger tab: what is added, what it becomes, what changes after
  def fl_create_account_summary(kind, label, type)
    type_label = FinancialStatementAccount::TYPE_LABELS[type].to_s
    section = { "asset" => "Assets", "liability" => "Liabilities", "capital" => "Partners' capital" }.fetch(type, "its heading")
    what = SYSTEM_ACCOUNT_WRITES.fetch(kind.to_s, []).first&.last.to_s.sub(/\s*\([+−]\)\z/, "")
    fs_action_summary([
                        ["blue", "ti-plus", "A#{'n' if type_label.match?(/\A[AEIOU]/i)} #{type_label.downcase} account \"#{label}\" is added",
                         "Placed under #{section}; you can rename it later"],
                        ["green", "ti-link", "It becomes the #{label} system account", what.presence || "CapHive fills it from its own records"],
                        ["amber", "ti-refresh", "Draft statements change after Regenerate", "Locked statements keep their figures"]
                      ], intro_action: "Create account")
  end

  # A journal's kind with its icon, e.g. "⚑ Opening balance"
  def fl_journal_kind(journal)
    safe_join([tag.i(class: "ti #{JOURNAL_KIND_ICONS.fetch(journal.kind, 'ti-notebook')} text-muted"), journal.kind_label], " ")
  end

  # A setup step's number: a green tick when done, else the grey number
  def fl_step_badge(number, done:)
    tint = done ? "success" : "secondary"
    tag.span(done ? tag.i(class: "ti ti-check") : number.to_s,
             class: "d-inline-flex align-items-center justify-content-center rounded-circle flex-shrink-0 small bg-#{tint}-subtle text-#{tint}",
             style: "width: 26px; height: 26px;")
  end

  # The "what happens next" line of a journal page: [alert class, icon, message]
  def fl_journal_next_step(journal, refusal)
    preparers = journal.preparers.map(&:full_name).to_sentence.presence || "someone"
    if journal.draft? && journal.rejection_reason.present?
      ["alert-danger", "ti-alert-triangle", safe_join([tag.strong("Rejected:"), " #{journal.rejection_reason} Fix it and submit again; it doesn't count in statements until approved."])]
    elsif journal.draft?
      ["alert-info", "ti-pencil", safe_join([tag.strong("Draft — not counted yet."),
                                             " Check the lines, then Submit for approval; approvers tagged Fund accounting are told."])]
    elsif journal.submitted?
      who = refusal || "You can approve it"
      ["alert-info", "ti-user-check", safe_join([tag.strong("Waiting for approval."), " Prepared by #{preparers}. #{who}. Once approved it counts in statements from #{l(journal.journal_date)}."])]
    else
      ["alert-success", "ti-circle-check", safe_join([tag.strong("Approved"), " — counts in statements from #{l(journal.journal_date)}. ",
                                                      "Approved journals are never edited; use Reverse to undo one."])]
    end
  end

  # The two sides of a journal, in cents: assets and expenses vs liabilities, capital, income and gains
  def fl_journal_sides(lines)
    asset_side, other_side = lines.partition { |line| %w[asset expense].include?(line.account.account_type) }
    [asset_side.sum(&:amount_cents), other_side.sum(&:amount_cents)]
  end

  # A drill-down leg's [icon, theme colour], from its source; opening_id is the fund's opening-balance journal
  def fl_leg_icon(leg, opening_id)
    kind, id = leg.source
    case kind
    when :journal then id == opening_id ? %w[ti-flag secondary] : %w[ti-notebook secondary]
    when :capital_call then leg.label.start_with?("Collections") ? %w[ti-cash success] : %w[ti-file-invoice success]
    when :capital_distribution then %w[ti-arrow-back-up danger]
    when :portfolio_investment then %w[ti-briefcase info]
    when :entries then %w[ti-file-upload info]
    else %w[ti-chart-line secondary]
    end
  end

  # ⑨ Transactions page: a transaction's [icon, theme colour] — the drill-down's icons (fl_leg_icon), keyed by its kind
  def fl_txn_icon(txn, opening_id)
    case txn.kind
    when "journal" then txn.source.last == opening_id ? %w[ti-flag secondary] : %w[ti-notebook secondary]
    when "capital_call" then %w[ti-file-invoice success]
    when "collection" then %w[ti-cash success]
    when "distribution" then %w[ti-arrow-back-up danger]
    when "trade" then %w[ti-briefcase info]
    when "entries" then %w[ti-file-upload info]
    else %w[ti-chart-line secondary]
    end
  end

  # What a transaction (or a drill-down leg) came from, linked to its record in the whole window (uploaded entries and
  # valuations have no single record: plain text)
  def fl_source_link(label, source)
    kind, id = source
    path = case kind
           when :capital_call then capital_call_path(id)
           when :capital_distribution then capital_distribution_path(id)
           when :portfolio_investment then portfolio_investment_path(id)
           when :journal then fund_ledger_journal_path(id)
           end
    path ? link_to(label, path, target: "_top") : label
  end

  # ⑨ A transaction's one-line explanation under its label (the Transactions page)
  def fl_txn_hint(row, opening_id)
    txn = row.txn
    case txn.kind
    when "capital_call" then "Called from investors, owed from the due date"
    when "collection" then "Remittance payments received on this date"
    when "distribution" then "Completed payments on this date"
    when "trade" then "Portfolio investment ##{txn.source.last}"
    when "journal" then txn.source.last == opening_id ? "Opening balance · #{row.lines.size} lines" : "Manual journal · approved"
    when "valuation" then "Holdings' fair value minus cost, on the last date shown"
    else
      mirror = row.lines.find { |e| e.note == "settles against" }
      mapped = row.lines.find { |e| e.note != "settles against" }
      if mirror && mapped then "Mapped to #{mapped.account.name}, which settles against #{mirror.account.name}"
      elsif mapped then "Mapped to #{mapped.account.name}"
      end
    end
  end
end
