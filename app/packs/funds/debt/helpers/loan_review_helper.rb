# ⑨ The words of a Loan Review, on its page and in Monday's email alike. Amounts in full, as in emails; dates by l(...), which
# the email writes its own way.
# Worked example H-GE — openspec/changes/debt-fund-management/phase9-agents.md#44-loan-review-loanreviewagent-one-fund-per-run-mondays
module LoanReviewHelper
  REVIEW_STATES = { **LoanCovenantList::RESULTS, "due" => "Result due" }.freeze

  def loan_review_money(row) = FundLedgerFormat.money(row["cents"], row["currency"])

  def loan_review_day(iso) = iso && l(Date.iso8601(iso))

  # "4.3x against at most 4.0x"
  def loan_review_covenant(row)
    return if row["value"].nil?

    "#{row['value']} against #{LoanCovenantLimit::COMPARES[row['compare']].to_s.downcase} #{row['limit']}"
  end

  # Text for a person to copy into their own email. CapHive never sends it
  def loan_review_reminder(row, fund_name)
    payments = row["payments"].to_i == 1 ? "A payment" : "#{row['payments']} payments"
    "Dear #{row['borrower']}, #{payments.downcase_first} on your loan \"#{row['loan']}\" from #{fund_name} #{row['payments'].to_i == 1 ? 'is' : 'are'} overdue. " \
      "#{loan_review_money(row)} has been unpaid since #{loan_review_day(row['since'])}. Please pay it, or tell us when you will. If you have paid already, please send us the bank reference."
  end
end
