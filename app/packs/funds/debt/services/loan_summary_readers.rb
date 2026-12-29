# ④ ⑨ Who hears about a fund's loans by email: the firm's own staff tagged FundOps or FundAccounting who can see the fund,
# never an investor or an advisor. One rule for the morning summary (LoanDailyJob) and the Monday review (LoanReviewAgent).
# Worked examples H24, H-GE — openspec/changes/debt-fund-management/phase9-agents.md#10-notifications
module LoanSummaryReaders
  def self.of(fund)
    recipients = EvergreenRecipients.new(fund)
    tagged = recipients.tagged(EvergreenRecipients::OPS) | recipients.tagged(EvergreenRecipients::ACCOUNTING)
    tagged.reject { |user| LoanPolicy.outsider?(user) }
  end
end
