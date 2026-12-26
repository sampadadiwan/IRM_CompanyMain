# ⑨ What a fund has on record, as the plain values LoanStatementMatcher works with. The same few queries whatever the
# number of loans, payments or statement rows.
# Worked examples H-GA, E-GB — openspec/changes/debt-fund-management/phase9-agents.md#11-queries-and-limits
module LoanStatementRecords
  module_function

  # @param loans [ActiveRecord::Relation] the fund's loans this person may see
  def matcher(loans, currency:)
    LoanStatementMatcher.new(loans: lines(loans), recorded: recorded(loans), currency:)
  end

  def lines(loans)
    lent = LoanAttentionList.lent(loans).order(:borrower_name, :id).to_a
    # A payment waiting for its rate has no amount yet
    dues = LoanDue.where(loan_id: lent.map(&:id), state: %w[open part]).includes(:live_matches).order(:due_on, :id).group_by(&:loan_id)
    lent.map do |loan|
      mine = dues.fetch(loan.id, []).map { |due| LoanStatementMatcher::Due.new(id: due.id, due_on: due.due_on, state: due.state, left: due.left_by_part) }
      LoanStatementMatcher::LoanLine.new(id: loan.id, borrower: loan.borrower_name, name: loan.name, currency: loan.currency, open: loan.status == "active", dues: mine)
    end
  end

  # Money that came in and still counts
  def recorded(loans)
    LoanReceipt.live.cash.where(loan_id: loans.unscope(:order).select(:id)).order(:id).pluck(:loan_id, :reference, :received_on, :cash_cents)
               .map { |loan_id, reference, on, cents| LoanStatementMatcher::Recorded.new(loan_id:, reference:, on:, cents:) }
  end
end
