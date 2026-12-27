# ⑥ What the loan screens say: money, badges, the rate in one phrase, and the one line that names the next step.
# Worked examples H1, H8, H11, E8, H17 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
# H19, H22, H25, H39, E22, E25, E27 — business-rules.md#2-dues-receipts-and-overdue--phase-2
module LoansHelper
  LOAN_BADGES = { "draft" => %w[secondary ti-pencil], "submitted" => %w[warning ti-user-check], "approved" => %w[info ti-circle-check],
                  "active" => %w[success ti-circle-check], "closed" => %w[secondary ti-lock] }.freeze
  # Shown instead of Active when the loan isn't performing
  CREDIT_BADGES = { "watch" => %w[info ti-eye], "default" => %w[danger ti-alert-octagon], "restructured" => %w[secondary ti-refresh] }.freeze
  DUE_BADGES = { "open" => "secondary", "part" => "warning", "paid" => "success", "waiting_for_rate" => "warning" }.freeze
  # The four steps of Add loan (StepPills)
  LOAN_STEPS = [[:borrower, "Borrower", "ti-building"], [:terms, "Terms", "ti-file-text"],
                [:schedule, "Check schedule", "ti-calendar"], [:finish, "Submit", "ti-send"]].freeze

  # In the units the user picked (crores, lakhs, millions), as on every other fund screen
  def loan_money(cents, currency) = money_to_currency(Money.new(cents.to_d, currency), params)

  # In the Loan book: the loan's own currency, with the fund's below it when they differ, so the column adds up to its
  # total (H17)
  def loan_book_money(loan, cents)
    own = loan_money(cents, loan.currency)
    return own if loan.currency == @fund.currency || cents.to_d.zero?

    converted = @fund_currency.convert(cents, loan.currency)
    safe_join([own, tag.div(converted ? loan_money(converted, @fund.currency) : "No exchange rate", class: "text-muted")])
  end

  # A dash reads better than ₹0.00 in a column of payments
  def loan_amount(cents, currency) = cents.to_d.zero? ? "–" : loan_money(cents, currency)

  # In the Loan book: from the page's grouped sum (LoansController#load_rows), and nothing before approval
  def loan_undrawn(loan) = loan.status.in?(%w[approved active]) ? loan.commitment_cents - @drawn.fetch(loan.id, 0) : 0

  def loan_badge(loan)
    # A closed loan is closed, however it got there
    credit = CREDIT_BADGES[loan.credit_status] unless loan.status == "closed"
    colour, icon = credit || LOAN_BADGES.fetch(loan.status)
    tag.span(safe_join([tag.i(class: "ti #{icon} me-1"), credit ? loan.credit_label : loan.status_label]), class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # A payment's state on the loan page. Before any money is lent the payments are only a plan, so none is late (E12)
  def loan_due_badge(due, lent: false)
    if lent && due.state.in?(%w[open part]) && due.unpaid_cents.positive? && due.due_on < Time.zone.today
      label = "Overdue, #{pluralize(due.days_late, 'day')}"
      # The longest badge of the column: it wraps, so the table fits a laptop
      return tag.span(due.state == "part" ? "#{label} (part paid)" : label, class: "badge bg-danger-subtle text-danger text-wrap text-start lh-base")
    end
    # Its period hasn't begun, so nobody could have recorded the rate yet
    return tag.span("Rate not set yet", class: "badge bg-secondary-subtle text-secondary") if due.state == "waiting_for_rate" && due.period_from > Time.zone.today
    # Forgiven, or added to the loan (H-C, H-D). Only where the page has read what settled it
    return tag.span(loan_settled_words(due), class: "badge bg-secondary-subtle text-secondary") if due.settled_without_money? && due.live_matches.loaded?
    # Interest added to the loan is never paid in cash
    return tag.span("Added to the loan", class: "badge bg-info-subtle text-info") if due.total_cents.zero? && due.pik_cents.positive? && due.due_on <= Time.zone.today

    colour = DUE_BADGES.fetch(due.state, "secondary")
    tag.span(loan_due_label(due), class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # A payment's state in words, on screen only: "Due" would read as if a payment dated after today were owed already
  def loan_due_label(due) = due.state == "open" && due.due_on > Time.zone.today ? "Not due yet" : due.state_label

  def loan_settled_words(due) = due.live_matches.map(&:loan_receipt).select(&:non_cash?).map { |r| loan_receipt_kind(r).first }.uniq.to_sentence

  # "45 days late", "2 days early" or "on time": never a minus (E27)
  def loan_timing(due_on, paid_on)
    return if paid_on.nil?

    days = (paid_on - due_on).to_i
    return "on time" if days.zero?

    "#{pluralize(days.abs, 'day')} #{days.positive? ? 'late' : 'early'}"
  end

  def loan_charge_name(due) = LoanChargeRecorder::TYPES.fetch(due.charge_type, "Charge")

  # "84.00": at least two decimals, and more only when the rate has them (H25)
  def loan_fx_rate(rate) = number_with_precision(rate, precision: 6).sub(/(\.\d{2}\d*?)0+\z/, '\1')

  # "14%", "SOFR + 5.5%" or "Payment list"
  def loan_rate(version)
    return "–" if version.nil?
    return "Payment list" if version.uploaded?

    interest = version.terms["interest"].to_h
    return "–" if interest["rate_pct"].blank? && interest["spread_pct"].blank?

    interest["type"] == "floating" ? "#{interest['benchmark']} + #{loan_pct(interest['spread_pct'])}" : loan_pct(interest["rate_pct"])
  end

  def loan_pct(value)
    number = LoanTerms.number(value)
    number ? "#{number_with_precision(number, precision: 4, strip_insignificant_zeros: true)}%" : "–"
  end

  # tabindex: Bootstrap shows a tooltip on focus too, so people who use the keyboard can read it
  def loan_tip(text) = tag.i(class: "ti ti-info-circle text-muted ms-1", tabindex: 0, role: "img", data: { bs_toggle: "tooltip" }, title: text, 'aria-label': text)

  # What's next, in one sentence. E8 names the missing rate and its date
  def loan_next_step(loan, latest, dues)
    waiting = loan_waiting_due(dues)
    if latest.submitted? then "Version #{latest.version_no} of the terms is waiting for approval. An approver has to approve it before it applies."
    elsif latest.editable? then latest.version_no == 1 ? "Finish the terms and send them for approval." : "Finish the new terms and send them for approval. The current terms still apply."
    elsif loan.status == "approved" then ["The terms are approved. Record the draw when the money is lent.", (loan_waiting_for_rate(latest, waiting) if waiting)].compact.join(" ")
    elsif loan.status == "closed" then loan_closed_words(loan)
    elsif loan.in_default? then loan_default_words(loan, dues)
    # H39
    elsif (late = loan_late(loan, dues)) then "#{loan_money(late[:cents], loan.currency)} has been overdue for #{pluralize((Time.zone.today - late[:from]).to_i, 'day')}. Record the receipt when it arrives. If the borrower may not pay, open Credit."
    elsif waiting then loan_waiting_for_rate(latest, waiting)
    elsif loan.next_due_on && loan.next_due_cents.positive? then "#{loan_money(loan.next_due_cents, loan.currency)} is due on #{l(loan.next_due_on)}. Record the receipt when the money arrives."
    elsif loan.next_due_on then "The next payment is due on #{l(loan.next_due_on)}. Its amount is known once the rate is set."
    else "Nothing is due."
    end
  end

  # Repaid, forgiven or swapped to the end (E-I), or closed by a write-off (H57)
  def loan_closed_words(loan)
    unless loan.closed_by_write_off?
      ended = loan.ended_by_restructure
      return "The loan is repaid. Nothing more is due." if ended.nil?

      return "Closed: #{ended == 'swapped' ? 'swapped for shares' : 'forgiven'}. Nothing more is due."
    end

    "#{loan_money(loan.written_off_cents, loan.currency)} of principal was written off and the loan is closed. Nothing more is due."
  end

  def loan_default_words(loan, dues)
    late = loan_late(loan, dues)
    owed = "#{loan_money(late[:cents], loan.currency)} has been overdue for #{pluralize((Time.zone.today - late[:from]).to_i, 'day')}. " if late
    "The loan is in default. #{owed}Interest isn’t counted as income, and no more can be lent. See Credit for what was decided."
  end

  # What is late today and since when, from the payments on the page, or nil. The stored figure can be a day old
  def loan_late(loan, dues)
    return if loan.loan_draws.none?

    late = dues.select { |d| d.state.in?(%w[open part]) && d.due_on < Time.zone.today && d.unpaid_cents.positive? }
    { cents: late.sum(0.to_d, &:unpaid_cents), from: late.map(&:due_on).min } if late.any?
  end

  # The pills of the Loans screens, in order
  def loan_screens(fund, embedded)
    {
      "overview" => ["Overview", "ti-layout-dashboard", fund_loan_overview_path(fund, embedded:)],
      "book" => ["Loan book", "ti-building-bank", fund_loans_path(fund, embedded:)],
      "dues" => ["Dues", "ti-calendar-dollar", fund_loan_dues_path(fund, embedded:)],
      "credit" => ["Credit", "ti-shield-check", fund_loan_credit_path(fund, embedded:)],
      "close" => ["Period close", "ti-lock-check", fund_loan_period_closes_path(fund, embedded:)],
      # Only once the fund has a facility (E64)
      **fund_borrowing_screen(fund, embedded)
    }
  end

  # The first payment whose period has begun without its rate
  def loan_waiting_due(dues) = dues.find { |d| d.state == "waiting_for_rate" && d.period_from <= Time.zone.today }

  def loan_next_due_amount(loan)
    loan.next_due_on && loan.next_due_cents.zero? ? "Waiting for rate" : loan_money(loan.next_due_cents, loan.currency)
  end

  # "14%, matures 01/04/2029": the line under a loan's name in the Loan book
  def loan_in_short(terms)
    return "Terms not filled in" if terms.nil? || terms.maturity_on.nil?

    "#{loan_rate(terms)}, matures #{l(terms.maturity_on)}"
  end

  # E8
  def loan_waiting_for_rate(version, due)
    "Waiting for rate: record #{version.terms.dig('interest', 'benchmark')} for #{l(due.period_from)}, so the payment due #{l(due.due_on)} can be worked out."
  end

  # Approve popup: what happens the moment it is clicked
  def loan_approve_summary(version, loan)
    first = version.version_no == 1
    amount = loan_money(LoanTerms.cents(version.terms.dig("principal", "face_value")), loan.currency)
    fs_action_summary([
                        ["amber", "ti-building-bank", "#{amount} to #{loan.borrower_name}", loan_in_short(version)],
                        ["green", "ti-circle-check", "Version #{version.version_no} becomes the terms in force", "They can't be edited afterwards; a change is a new version"],
                        ["blue", "ti-calendar", first ? "Every payment is scheduled" : "Unpaid payments after #{l(version.effective_from)} are worked out again",
                         first ? "This first schedule is kept as the original" : "Paid ones never change"],
                        ["grey", "ti-cash", first ? "Nothing is lent yet" : "The holding isn't changed", first ? "Record a draw when the money goes to #{loan.borrower_name}" : "Only what is due changes"]
                      ], intro_action: "Approve")
  end

  # Which action fits what happened, in the Change terms popup
  CHANGE_GUIDE = [
    ["The borrower gets more time, a new rate or new payment dates", "Continue here"],
    ["A draw was typed with the wrong date or amount", "Cancel, then choose Correct beside the draw"],
    ["Part of the loan is forgiven, unpaid interest is added to the loan, or it is swapped for shares",
     "Cancel, then choose Actions, Restructure. Changing the terms would not reduce or increase what is owed"]
  ].freeze

  # Change terms popup: what a new version does, and what it leaves alone (H34)
  def loan_change_terms_summary
    fs_action_summary([
                        ["blue", "ti-file-text", "A draft of the new terms is started", "It begins as a copy of today's terms. You choose the date it applies from"],
                        ["amber", "ti-user-check", "Nothing changes until it is approved", "The loan runs on today's terms until then"],
                        ["green", "ti-calendar", "Unpaid payments after that date are then worked out again", "Paid ones, and those due earlier, stay as they are"],
                        ["grey", "ti-building-bank", "What was lent stays the same", "So do the amount outstanding and the fund's holding"]
                      ], intro_action: "Start the new terms")
  end

  def loan_reject_summary(names)
    fs_action_summary([
                        ["amber", "ti-arrow-back-up", "Goes back to Draft", "Nothing is scheduled from these terms"],
                        ["blue", "ti-message", "#{names.presence || 'The preparer'} sees your reason", "It is shown on the loan's page"],
                        ["grey", "ti-pencil", "They fix it and send it again", "It then needs approval as before"]
                      ], intro_action: "Reject")
  end

  # Record receipt popup: what saving does to the fund's income, the loan and what is late, as [icon, sentence]
  def loan_receipt_effects(loan, plan, sent)
    fund = loan.fund
    lines = []
    if plan.income.positive?
      tax = LoanTerms.cents(sent[:tax])
      lines << ["ti-coins text-success", ["#{loan_money(plan.income, loan.currency)} is added to the fund’s income", (" as #{loan_money((plan.income * plan.rate).round, fund.currency)}, at #{loan_fx_rate(plan.rate)}" if plan.rate),
                                          (". This counts the #{loan_money(tax, loan.currency)} of tax withheld" if tax.positive?), "."].join]
    end
    if plan.principal.positive?
      lines << ["ti-building-bank text-primary", "#{loan_money(plan.principal, loan.currency)} is principal: the loan and the fund’s holding fall by that share."]
      lines << ["ti-arrows-exchange text-primary", "The holding may show a gain or loss on it, from the change in the exchange rate since the money was lent."] if plan.rate
      lines << ["ti-calendar text-primary", "Later payments are worked out again on the smaller loan."] if plan.early.positive? && !plan.closes
    end
    lines << ["ti-wallet text-info", "#{loan_money(plan.on_account, loan.currency)} is kept on account for a later payment."] if plan.on_account.positive? && !sent.key?(:apply)
    lines << if plan.overdue_cents.positive?
               ["ti-clock-exclamation text-danger", "#{loan_money(plan.overdue_cents, loan.currency)} stays overdue, from #{l(plan.overdue_from)}."]
             else
               ["ti-circle-check text-success", "Nothing stays overdue."]
             end
    if plan.closes
      left = loan.undrawn_cents
      lines << ["ti-lock text-secondary", "The loan is repaid and closes.#{" The #{loan_money(left, loan.currency)} not yet lent can no longer be lent." if left.positive?}"]
    end
    lines
  end

  # Reverse popup: what one receipt made, and what happens to it (H23)
  def loan_reverse_summary(receipt)
    loan = receipt.loan
    matches = receipt.loan_receipt_matches
    income = matches.sum { |m| m.fee_cents + m.interest_cents }
    principal = matches.sum(&:principal_cents) + receipt.early_principal_cents
    dates = matches.map { |m| l(m.loan_due.due_on) }
    amount = receipt.kind == "applied" ? -receipt.on_account_cents : receipt.gross_cents
    fs_action_summary([
      (["amber", "ti-calendar", "#{'Payment'.pluralize(dates.size)} due #{dates.to_sentence} #{dates.one? ? 'is' : 'are'} unpaid again", "Days late count from the original date, as if the money never came"] if dates.any?),
      (["red", "ti-coins", "#{loan_money(income, loan.currency)} leaves the fund's income", "Its income entry is removed"] if income.positive?),
      (["red", "ti-building-bank", "#{loan_money(principal, loan.currency)} goes back on the loan", "The fund's holding gets its units back#{', and later payments are worked out again' if receipt.early_principal_cents.positive?}"] if principal.positive?),
      (["blue", "ti-wallet", "#{loan_money(receipt.on_account_cents.abs, loan.currency)} #{receipt.on_account_cents.positive? ? 'is no longer on account' : 'goes back on account'}", "It was #{receipt.on_account_cents.positive? ? 'left over from this receipt' : 'used for this payment'}"] unless receipt.on_account_cents.zero?),
      ["grey", "ti-list-details", "The receipt stays on record", "Shown as reversed, with your reason: #{loan_money(amount, loan.currency)} on #{l(receipt.received_on)}"]
    ].compact, intro_action: "Reverse receipt")
  end

  # Shown together as one row each: the rate (loan_rate) and the premium
  RATE_PATHS = %w[interest.type interest.rate_pct interest.benchmark interest.spread_pct].freeze
  PREMIUM_PATHS = %w[redemption_premium.type redemption_premium.value].freeze
  # They do nothing on a fixed rate
  FLOATING_PATHS = %w[interest.floor_pct interest.cap_pct].freeze
  YEARLY_PATHS = %w[interest.pik_rate_pct penal_rate_pct].freeze

  # The terms as rows of the Terms table: every term LoanTermPaths knows, and only what was agreed. Whoever submits or
  # approves reads this, so a new term shows here by itself
  def loan_terms_rows(version, currency)
    [
      *LoanTermPaths::FIELDS.keys.filter_map { |path| loan_terms_row(version, path, currency) },
      ["Seniority", version.seniority], ["Security", version.security_note], ["Rating", version.rating], ["Where it is agreed", version.source_reference]
    ].select { |row| row.last.present? }
  end

  # [name, value] of one term, or nil when it wasn't agreed or another row says it
  def loan_terms_row(version, path, currency)
    value = loan_readable_term(path, LoanTermPaths.get(version.terms, path))
    case path
    # Always there, even on a draft with nothing filled in
    when "principal.face_value" then [LoanTermPaths.label(path), loan_money(LoanTerms.cents(value), currency)]
    when "interest.type" then ([LoanTermPaths.label("interest.rate_pct"), loan_rate(version)] unless version.uploaded?)
    when "redemption_premium.type" then [LoanTermPaths.label(path), loan_premium(version.terms["redemption_premium"], currency)]
    when *RATE_PATHS, *PREMIUM_PATHS then nil
    else
      return if value.blank? || (path.in?(FLOATING_PATHS) && version.terms.dig("interest", "type") != "floating")

      shown = loan_term_value(path, value, currency)
      [LoanTermPaths.label(path), path.in?(YEARLY_PATHS) ? "#{shown} a year" : shown]
    end
  end

  # A draft keeps whatever was typed (E5), so a date that can't be read, or a row without one, is left out
  def loan_readable_term(path, value)
    case LoanTermPaths.kind(path)
    when :date then value if LoanTerms.date(value)
    when :rows then Array(value).select { |row| LoanTerms.date(row["on"] || row["from"]) }
    else value
    end
  end

  # "₹5,00,000.00", "5% of the loan" or "To reach a yearly return of 18%"
  def loan_premium(premium, currency)
    return if premium.blank? || premium["value"].blank?

    case premium["type"]
    when "amount" then loan_money(LoanTerms.cents(premium["value"]), currency)
    when "pct" then "#{loan_pct(premium['value'])} of the loan"
    when "irr" then "#{LoanTerms::PREMIUM_TYPES['irr']} #{loan_pct(premium['value'])}"
    end
  end

  # "as of 30/09/2026" under Value: the date of the price behind it. One query. A closed loan is worth nothing, whatever
  # its last price was
  def loan_valued_on(loan, holding)
    return if holding.nil? || loan.status == "closed"

    on = holding.portfolio_investments.where("portfolio_investments.quantity > 0").joins(:valuation).maximum("valuations.valuation_date")
    "as of #{l(on)}" if on
  end

  # Beside "Original" in Payments. The first schedule of a floating loan has no interest where no rate was
  # recorded yet (LoanScheduleBuilder#rate_for)
  def loan_original_tip(loan)
    first = loan.versions.first
    floating = first && first.terms.dig("interest", "type") == "floating"
    ["What the first approved schedule promised for this date.", ("For a floating loan it leaves out interest where the rate wasn’t known yet." if floating)].compact.join(" ")
  end
end
