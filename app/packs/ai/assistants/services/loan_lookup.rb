# frozen_string_literal: true

# What the four loan reviews share (LoanBook, LoanPaymentRecord, LoanCovenantsAndDecisions, LoanCashPlan): one fund's loans as this user may
# see them, each with its terms, and the figures behind the fund's saved loan ratios. Read only, and a fixed number of queries whatever the
# number of loans.
#
# Figures come from the services behind the loan screens (DebtRatioFigures, LoanCovenantList, FundBorrowingFigures), so an answer never
# disagrees with a ratio or a screen.
class LoanLookup
  include McpLoanSupport

  # The fund asked about, or the only one with loans: a firm with one debt fund shouldn't have to name it
  # @param tool [#loan_fund, #visible_loans] a loan lookup (McpLoanSupport)
  # @return [Array(Fund, String)] [fund, nil] or [nil, why not]
  def self.fund_for(tool, user, fund_id)
    return tool.loan_fund(user, fund_id) if fund_id.present?

    funds = Fund.where(id: tool.visible_loans(user).unscope(:order).distinct.select(:fund_id)).order(:name, :id).limit(McpFixedListSupport::MAX_LIMIT).to_a
    return [funds.first, nil] if funds.one?
    return [nil, "No fund you can see has loans"] if funds.empty?

    [nil, "Say which fund: #{funds.map { |fund| "#{fund.name} (fund_id #{fund.id})" }.join(', ')}"]
  end

  attr_reader :user, :fund, :on

  def initialize(user, fund, on: Time.zone.today)
    @user = user
    @fund = fund
    @on = on
  end

  private

  # Every loan of the fund this user may see, each holding its fund and terms, so neither is read loan by loan
  def loans
    @loans ||= begin
      list = Pundit.policy_scope!(user, Loan).where(fund_id: fund.id).reorder(:borrower_name, :id).to_a
      versions = LoanTermsVersion.where(investment_instrument_id: list.map(&:investment_instrument_id)).order(:version_no).group_by(&:investment_instrument_id)
      list.each do |loan|
        loan.association(:fund).target = fund
        loan.versions = versions.fetch(loan.investment_instrument_id, [])
      end
    end
  end

  # The ratios' own figures for today, from the same loans
  def figures = @figures ||= DebtRatioFigures.call(fund, on, loans:)

  # Nothing was lent on the others: their payments are only a plan
  def lent = figures.loans

  # A saved ratio's text, worked out for today by its own definition ("32%", or "n/a")
  def ratio(key) = DebtRatioCalcs.new(DebtRatioDefinitions.find(key), figures).result.text

  # What a loan runs on, or its latest terms while none is approved
  def terms(loan) = loan.active_version || loan.latest_version

  # An amount from the ratios' figures, which are in the fund's currency; nil when it isn't known
  def known(amount) = amount.is_a?(DebtRatioFigures::Missing) ? nil : amount

  def in_fund_currency(cents) = loan_money(cents, fund.currency)

  # One total for each currency, never one over several: [{ amount:, currency: }]
  # @param rows [Array<Array(String, Numeric)>] [currency, cents]
  def totals(rows)
    rows.group_by(&:first).filter_map { |currency, same| loan_money_if_any(same.sum(0.to_d) { |_, cents| cents.to_d }, currency) }
  end

  # The rows shown, with the true count when there are more
  def shown(name, rows)
    page = most_rows(rows)
    cut_note(page.size, rows.size).merge(name => page)
  end

  def percent(part, whole) = whole.to_d.positive? ? (part.to_d * 100 / whole).round(1).to_f : nil
end
