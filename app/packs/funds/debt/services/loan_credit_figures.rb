# ⑤ What the fund's Credit screen counts: loans in default, open suggestions, covenants breached and decisions waiting.
# The Watchlist is every loan that someone should look at: any status but performing, an open suggestion, or a breach
# nobody has waived (S1). One query each for loans, decisions, breaches and covenants.
# Worked examples H48, H54, H59 — openspec/changes/debt-fund-management/business-rules.md#5-credit-covenants-and-ratios--phase-4
class LoanCreditFigures
  def initialize(fund, user:, on: Time.zone.today)
    @fund = fund
    @user = user
    @on = on
  end

  # Every loan of the fund this user may see and that isn't closed
  def loans = @loans ||= Pundit.policy_scope!(@user, Loan).current.where(fund_id: @fund.id).order(:borrower_name, :id).to_a

  def in_default = loans.select(&:in_default?)

  def suggestions = decisions.select(&:suggested?)

  # Oldest request first
  def waiting = decisions.select(&:requested?).sort_by { |d| [d.requested_at || d.created_at, d.id] }

  # Covenants whose latest result is a breach that isn't waived
  def breaches = @breaches ||= LoanCovenantTest.breached(@on).where(loan_covenants: { loan_id: loans.map(&:id) }).pluck("loan_covenants.loan_id")

  def watchlist
    @watchlist ||= loans.select { |loan| loan.credit_status != "performing" || loan.id.in?(breaches) || suggestions.any? { |d| d.loan_id == loan.id } }
  end

  def covenants_count = @covenants_count ||= LoanCovenant.running.where(loan_id: loans.map(&:id)).count

  private

  # With who asked, in the same query. Each gets its loan from the list above, so none is read again
  def decisions
    @decisions ||= LoanCreditDecision.open.where(loan_id: loans.map(&:id)).eager_load(:requested_by).order(:id).to_a.each do |decision|
      decision.association(:loan).target = loans.find { |loan| loan.id == decision.loan_id }
    end
  end
end
