# ⑤ What the Watch, Default and Performing popups and the Watchlist say, with the figures before and after.
# Worked examples H48, H54, H55, E49 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
module LoanCreditStatusHelper
  WATCHLIST_BADGES = { "default" => ["danger", "ti-alert-octagon", "In default"], "overdue" => %w[danger ti-clock-exclamation Overdue], "watch" => %w[info ti-eye Watch],
                       "restructured" => %w[secondary ti-refresh Restructured], "performing" => %w[success ti-circle-check Performing] }.freeze
  # Which action fits what happened, in all three popups
  STATUS_GUIDE = [
    ["The borrower is late or slipping, but should still pay", "Watch. Nothing about the money changes"],
    ["You no longer expect interest to be paid", "Default. Interest stops counting as income, and the borrower still owes it"],
    ["The loan is worth less than what is owed", "Change value. The status stays as it is"],
    ["The money is lost for good", "Default first, then Write off"],
    ["Everything overdue is paid", "Return to performing. Interest counts again"]
  ].freeze

  def loan_status_guide
    rows = STATUS_GUIDE.map { |what, action| tag.tr(tag.td(what) + tag.td(action)) }
    tag.div(class: "table-responsive") do
      tag.table(class: "table table-bordered align-middle mb-0", id: "loan_status_guide") do
        tag.thead(tag.tr(tag.th("What happened") + tag.th("What to do"))) + tag.tbody(safe_join(rows))
      end
    end
  end

  def loan_watch_summary(loan)
    fs_action_summary([
                        ["blue", "ti-eye", "#{loan.borrower_name} joins the Watchlist", "The loan shows Watch to everyone who can open it"],
                        ["green", "ti-coins", "Interest goes on counting as income", "Payments, days late and the loan's value stay as they are"],
                        ["grey", "ti-arrow-back-up", "You can go back at any time", "Return to performing needs no approval from Watch"]
                      ], intro_action: "Move to Watch")
  end

  # H55
  def loan_default_summary(loan, decision)
    loan_decision_effects(decision, [
                            ["red", "ti-coins", "#{loan_money(decision.amount_cents, loan.currency)} of interest leaves income", "It was counted and never received. It shows as Reversed on the Income tab, in #{loan_month(decision.effective_on)}"],
                            ["amber", "ti-calendar-pause", "Interest stops counting from #{l(decision.effective_on)}", "Money received from that day is income when it arrives"],
                            ["grey", "ti-building-bank", "#{loan.borrower_name} still owes everything", "Payments, days late and penal charges go on as before"],
                            ["blue", "ti-chart-line", "The loan's value doesn't change", "Use Change value if you expect less back. No more money can be lent on this loan"]
                          ])
  end

  # E49
  def loan_performing_summary(loan, decision)
    if loan.credit_status == "watch"
      cards = [["green", "ti-circle-check", "The loan shows Performing again", "It leaves the Watchlist, unless something else there needs an answer"],
               ["grey", "ti-coins", "Nothing about the money changes", "Interest was counted all along"]]
      return fs_action_summary(cards, intro_action: "Return to performing")
    end

    held = loan.interest_stopped? ? LoanNonAccrual.held(loan, decision.effective_on) : 0
    loan_decision_effects(decision, [
      ["green", "ti-coins", "Interest counts as income again", "From the day this is approved"],
      ["grey", "ti-lock", "Earlier months keep their figures", "Nothing already reported changes"],
      (["amber", "ti-calendar", "#{loan_money(held, loan.currency)} earned while in default stays out for now", "It counts when the borrower pays it"] if held.positive?),
      ["blue", "ti-chart-line", "The loan's value doesn't change", "Use Change value if you now expect more back"]
    ].compact)
  end

  # ---------- Watchlist ----------
  def loan_watchlist_badge(row)
    colour, icon, label = WATCHLIST_BADGES.fetch(row.state)
    tag.span(safe_join([tag.i(class: "ti #{icon} me-1"), label]), class: "badge bg-#{colour}-subtle text-#{colour}")
  end

  # "200 days late, ₹54,00,000.00 unpaid. Interest stopped counting from 11/12/2026"
  def loan_watchlist_why(row)
    loan = row.loan
    [("#{pluralize(loan_days_late(loan), 'day')} late, #{loan_money(loan.overdue_cents, loan.currency)} unpaid" if loan.overdue_cents.positive?),
     ("Interest stopped counting from #{l(loan.non_accrual_from)}" if loan.in_default? && loan.non_accrual_from),
     ("Covenant breached: #{row.breaches.to_sentence}" if row.breaches.any?)].compact.join(". ").presence || "Nothing is overdue"
  end

  def loan_watchlist_next(row)
    loan = row.loan
    if row.decision&.requested? then "#{row.decision.label} is waiting for approval"
    elsif row.decision then "CapHive suggests #{row.decision.label}. Agree, or dismiss with a reason"
    elsif loan.in_default? then "Check that the value is still what you expect back"
    elsif row.breaches.any? then "Agree a fix with the borrower, or ask for a waiver"
    elsif loan.credit_status == "watch" then loan.overdue_cents.positive? ? "Follow up on the late payment" : "Return to performing when you are satisfied"
    else "Nothing needs a decision"
    end
  end

  # What this person can do about the row: links that open the decisions' popup and come back to the Credit screen
  def loan_watchlist_actions(row)
    loan = row.loan
    decision = row.decision
    return [loan_decision_button(decision, return_to: "credit")] if decision&.requested?
    return [] unless loan_editor?

    if decision
      # Taking the suggestion up fills the popup in; Dismiss asks for a reason first
      return [loan_watchlist_action(loan, decision.kind, decision_id: decision.id),
              loan_credit_link("Dismiss", review_loan_credit_decision_path(decision, return_to: "credit"), icon: "ti-x", colour: "secondary")]
    end
    return [loan_watchlist_action(loan, "value")] if loan.in_default?

    # The fix for a breach, or a waiver, is on the loan's Credit tab: loan_watchlist_next says so
    [(loan_covenants_link(loan) if row.breaches.any?), (loan_watchlist_action(loan, "performing") if loan.credit_status == "watch")].compact
  end

  # A page of its own, not the popup, so it looks like loan_credit_link but leaves the frame
  def loan_covenants_link(loan)
    link_to(loan_path(loan, tab: "credit-tab"), class: "btn btn-sm btn-outline-primary d-inline-flex align-items-center gap-1 text-nowrap", data: { turbo_frame: "_top" }) do
      safe_join([tag.i(class: "ti ti-checklist"), "Open covenants"])
    end
  end

  def loan_watchlist_action(loan, kind, **params)
    label, _title, icon = LoanCreditHelper::CREDIT_ACTIONS.fetch(kind)
    loan_credit_link(label, new_loan_loan_credit_decision_path(loan, kind:, return_to: "credit", **params), icon:)
  end

  # "40% of what is owed", only when both are in one currency
  def loan_watchlist_share(row, fund)
    loan = row.loan
    return if loan.currency != fund.currency || !loan.outstanding_cents.positive?

    "#{loan_pct((row.value_cents * 100 / loan.outstanding_cents).round(1))} of what is owed"
  end
end
