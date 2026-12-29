# ⑨ The review's figures in words, for the AI to write from and for LoanSummaryCheck to compare with: both see the same
# texts, so an amount is either there or it isn't. Dates as in emails ("Feb 14, 2027").
# Worked examples H-GE, E-GE — openspec/changes/debt-fund-management/phase9-agents.md#44-loan-review-loanreviewagent-one-fund-per-run-mondays
module LoanReviewFacts
  module_function

  # @param figures [Hash] LoanReviewFigures's
  # @return [Hash] texts and counts only
  def call(figures, fund)
    money = ->(cents, currency = figures["currency"]) { FundLedgerFormat.money(cents, currency) }
    totals = figures["totals"]
    income = figures["income"]
    {
      "fund" => fund.name, "date" => day(figures["on"]),
      "late" => { "loans" => figures["late"].size, "total" => money[totals["late"]],
                  "list" => figures["late"].map { |r| who(r).merge("amount" => money[r["cents"], r["currency"]], "unpaid since" => day(r["since"]), "days late" => r["days"], "payments" => r["payments"]) } },
      "expected from borrowers in the next 3 months" => { "payments" => figures["expected"].size, "total" => money[totals["expected"]],
                                                          "list" => figures["expected"].map { |r| who(r).merge("amount" => r["waiting"] ? "not known yet" : money[r["cents"], r["currency"]], "due" => day(r["due_on"])) } },
      "agreed and not lent yet" => { "loans" => figures["undrawn"].size, "total" => money[totals["undrawn"]] },
      "the fund must repay its lenders in the next 3 months" => { "repayments" => figures["repayments"].size, "total" => money[totals["repayments"]],
                                                                  "list" => figures["repayments"].map { |r| { "lender" => r["lender"], "amount" => money[r["cents"], r["currency"]], "due" => day(r["due_on"]) } } },
      "this quarter" => { "interest and fees earned" => money[income["earned"]], "due from borrowers" => money[income["due"]], "received of that" => money[income["received"]] },
      "covenants to look at" => { "count" => figures["covenants"].size,
                                  "list" => figures["covenants"].map { |r| who(r).merge("covenant" => r["covenant"], "result" => LoanReviewHelper::REVIEW_STATES.fetch(r["state"]), "figure" => r["value"], "limit" => r["limit"]).compact } },
      "loans ending in 90 days" => { "loans" => figures["maturities"].size, "list" => figures["maturities"].map { |r| who(r).merge("ends" => day(r["ends_on"]), "outstanding" => money[r["cents"], r["currency"]]) } }
    }
  end

  def who(row) = { "borrower" => row["borrower"], "loan" => row["loan"] }

  def day(iso) = I18n.l(Date.iso8601(iso), format: :email, locale: :en)
end
