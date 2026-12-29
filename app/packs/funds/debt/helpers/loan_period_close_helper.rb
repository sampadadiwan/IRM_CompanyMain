# ⑦ What the Period close screen says: badges, the checklist, and the wording of each popup.
# Worked examples H63–H66, E55–E59, X38, X42 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
module LoanPeriodCloseHelper
  CLOSE_BADGES = { "draft" => %w[secondary ti-pencil], "submitted" => %w[warning ti-hourglass], "closed" => %w[success ti-lock],
                   "reopen_requested" => %w[warning ti-hourglass], "reopened" => %w[secondary ti-lock-open] }.freeze
  # state => [colour, icon, label]
  CHECK_BADGES = { done: %w[success ti-check Done], now: %w[primary ti-arrow-right Now], check: %w[info ti-eye Check], blocked: ["danger", "ti-alert-circle", "To do"], later: %w[secondary ti-clock Later] }.freeze

  def loan_close_badge(close)
    colour, icon = CLOSE_BADGES.fetch(close.status)
    tag.span(safe_join([tag.i(class: "ti #{icon} me-1"), close.status_label]), class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  def loan_check_badge(state)
    colour, icon, label = CHECK_BADGES.fetch(state)
    tag.span(safe_join([tag.i(class: "ti #{icon} me-1"), label]), class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # Opens the popup of loan_period_closes/_modal
  def loan_close_link(label, path, icon:, style: "btn-outline-primary", id: nil)
    link_to path, class: "btn #{style} d-inline-flex align-items-center gap-1", id:, data: { turbo_frame: "loan_period_close_frame" } do
      safe_join([tag.i(class: "ti #{icon}"), label])
    end
  end

  # A period that hasn't ended: its figures stop at today (LoanIncomeStatement#last_day). Once sent or closed, the figures
  # are the period's own
  def loan_close_running?(period, close) = period.last > Time.zone.today && (close.nil? || close.draft?)

  # The day income and receivable go up to. Values and the journal keep the period's last day
  def loan_close_figures_on(period, close) = loan_close_running?(period, close) ? Time.zone.today : period.last

  # "₹35.00 lakh of ₹77.00 lakh due was received. ₹42.00 lakh is unpaid and carries forward"
  # due_by: the last day of a period still running, whose payments may not be due yet
  def loan_close_received(totals, currency, due_by: nil)
    return "Nothing fell due in this period" if totals[:due].zero?

    left = totals[:due] - totals[:received]
    text = "#{loan_money(totals[:received], currency)} received of #{loan_money(totals[:due], currency)} due#{" by #{l(due_by)}" if due_by}."
    unpaid = due_by ? "hasn't come in yet" : "is unpaid and will carry forward"
    left.positive? ? "#{text} #{loan_money(left, currency)} #{unpaid}. Only payments due in this period are counted. Older unpaid ones are on Dues." : "#{text} Nothing is unpaid"
  end

  # Loans still owed, and how many of them have a value
  def loan_close_valued(figures)
    owed = figures.select { |figure| figure.outstanding_cents.positive? }
    [owed.count(&:value_cents), owed.size]
  end

  # The total value, or words while no loan has one: ₹0.00 would read as if the loans were worth nothing
  def loan_close_value_text(figures, totals, currency)
    valued, owed = loan_close_valued(figures)
    valued.zero? && owed.positive? && totals[:value].zero? ? "Not entered yet" : loan_money(totals[:value], currency)
  end

  def loan_close_value_tip(figures, period)
    valued, owed = loan_close_valued(figures)
    text = "What the fund says its loans are worth on #{l(period.last)}, without interest receivable"
    valued < owed ? "#{text}. #{valued} of #{loans_counted(owed)} valued" : text
  end

  # { loan id => [value in cents, date of its price] } for the popup: what the loan was worth before. One query for all rows.
  # The price is chosen as LoanCloseBuilder#prices does, but may be from before the period
  def loan_close_last_values(rows, fund:, upto:)
    loans = rows.map(&:loan)
    ranked = Valuation.where(investment_instrument_id: loans.map(&:investment_instrument_id), owner_type: "Investor", owner_id: loans.map(&:portfolio_company_id),
                             valuation_date: ..upto, source: SourcePolicy.for(fund).price_sources)
                      .unscope(:order).select("valuations.investment_instrument_id", "valuations.valuation_date", "valuations.per_share_value_cents",
                                              Arel.sql("ROW_NUMBER() OVER (PARTITION BY valuations.investment_instrument_id ORDER BY valuations.valuation_date DESC, " \
                                                       "#{PriceResolver::SOURCE_RANK_SQL}, valuations.id DESC) AS price_rank"))
    prices = Valuation.unscoped.from(ranked, :valuations).where("valuations.price_rank = 1")
                      .pluck(:investment_instrument_id, :per_share_value_cents, :valuation_date).to_h { |id, cents, on| [id, [cents.to_d, on]] }
    rows.each_with_object({}) do |row, values|
      cents, on = prices[row.loan.investment_instrument_id]
      values[row.loan.id] = [(row.units * cents).round, on] if cents
    end
  end

  # Splits what stops the close: missing values are named under step 2, where they are entered; the rest under step 3
  def loan_close_problems(blockers) = blockers.partition { |problem| problem.action&.fetch(:path).to_s.include?("/loan_period_closes/values") }

  # "Orion Textiles needs a value", or for more "7 loans need a value: Kaveri Logistics, Mandovi Hotels, …"
  def loan_close_missing_values(problems)
    return problems.first.text if problems.one?

    "#{problems.size} loans need a value: #{problems.map { |problem| problem.text.delete_suffix(' needs a value') }.join(', ')}"
  end

  # One row of the checklist: the number (a tick when done), the title with its status, and the step's own text from the block.
  # The same number circles as the fund ledger's close page (FundLedgerCloseHelper#fl_close_step_title)
  def loan_close_step_row(number, title, state, id:, tip: nil, actions: nil, &)
    heading = tag.div(safe_join([tag.span(safe_join([tag.strong(title), (loan_tip(tip) if tip)].compact)), loan_check_badge(state)], " "), class: "d-flex flex-wrap align-items-center gap-2")
    tag.li(class: "list-group-item px-0 py-3", id:) do
      tag.div(class: "d-flex flex-wrap flex-md-nowrap align-items-start gap-3") do
        safe_join([fl_step_badge(number, done: state == :done), tag.div(safe_join([heading, capture(&)]), class: "flex-grow-1"),
                   (tag.div(actions, class: "flex-shrink-0") if actions.present?)].compact)
      end
    end
  end

  def loan_journal_lines(built)
    accounts = LoanLedgerAccounts.new(@fund)
    built.lines.map { |key, cents| [accounts.name(key), cents] }
  end

  # Title, colour and button of each step's popup
  def loan_close_step(close, step)
    { "approve" => ["Approve closing #{close.label}", "primary", "Approve and close"], "reject" => ["Send back #{close.label}", "danger", "Send back"],
      "withdraw" => ["Take back #{close.label}", "primary", "Take back"], "reopen" => ["Reopen #{close.label}", "primary", "Ask to reopen"],
      "approve_reopen" => ["Approve reopening #{close.label}", "primary", "Reopen period"], "reject_reopen" => ["Keep #{close.label} closed", "danger", "Keep closed"] }.fetch(step)
  end

  # What the step does, what stays the same and what to use instead (fs_action_summary cards)
  def loan_close_cards(close, step)
    to = l(close.period_to)
    nothing = ["grey", "ti-eye-off", "Nobody outside is told", "Nothing is sent to borrowers or investors"]
    case step
    when "approve"
      [["green", "ti-lock", "Dates to #{to} are locked", "Receipts, charges, draws, terms and credit decisions can only be dated #{l(close.period_to + 1)} or later"],
       close.fund_ledger_journal_id ? ["purple", "ti-book", "Its journal is approved with it", "Interest receivable and interest income, dated #{to}"] : ["grey", "ti-book-off", "No journal is posted", "The fund has no ledger running on that date, or nothing to post. The figures are kept here"],
       ["purple", "ti-chart-line", "Loan interest joins the fund's value", "Generate the fund's ratios again to see it. Values typed for this close are saved as the loans' prices on #{to}"],
       ["amber", "ti-lock-open", "To change something later", "Ask to reopen it. Only the latest closed period can be reopened"]]
    when "reject"
      [["purple", "ti-arrow-back-up", "It goes back to Draft", "Whoever prepared it is told in the app, with your reason"], ["green", "ti-shield-check", "Nothing is locked or posted", "Its journal is deleted. A new one is prepared when it is sent again"], nothing]
    when "withdraw"
      [["purple", "ti-arrow-back-up", "It goes back to Draft", "Approvers can no longer approve it, and its journal is deleted"], ["green", "ti-shield-check", "Nothing else changes", "Typed values are kept, so you can send it again"], nothing]
    when "reopen"
      [["amber", "ti-user-check", "An approver has to agree", "They are told by email and in the app. Until then the period stays closed"],
       ["purple", "ti-lock-open", "Then dates to #{to} can be used again", close.fund_ledger_journal_id ? "Its journal is reversed by a second journal, on the same date" : "It posted no journal, so nothing is reversed"],
       ["amber", "ti-chart-line", "Loan interest leaves the fund's value", "Until the period is closed again. Generate the ratios again to see it"],
       ["grey", "ti-history", "Its figures stay as history", "They are listed under Past closes as Reopened"]]
    when "approve_reopen"
      [["purple", "ti-lock-open", "Dates to #{to} can be used again", "Receipts and charges can be recorded or put right, then the period closed again"],
       close.reversal_journal_id ? ["purple", "ti-book", "The reversal journal is approved with it", "It takes back this close's journal, on the same date"] : ["grey", "ti-book-off", "No journal is reversed", "This close posted none"],
       ["amber", "ti-chart-line", "Loan interest leaves the fund's value", "Until the period is closed again. Saved ratios don't change until they are generated again"],
       ["grey", "ti-history", "Its figures stay as history", "They are listed under Past closes as Reopened"]]
    else
      [["green", "ti-lock", "The period stays closed", "Its figures and journal don't change"], ["purple", "ti-message", "Whoever asked is told in the app", "With your reason"], nothing]
    end
  end

  def loan_close_note_label(step) = { "reject" => "Reason for sending it back", "reopen" => "Why it must be reopened", "reject_reopen" => "Reason for keeping it closed" }[step]
end
