# ⑦ Cash interest and fees received and not yet paid out to investors. "Distribute interest" opens the ordinary distribution
# form filled in with it; saving that form marks the receipts, so the same interest isn't offered twice. Tax the borrower
# withheld never reached the fund, so it is shown beside the amount and not distributed (H70).
# Worked example H70 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanInterestDistribution
  # upto — the last receipt counted, so one that arrives while the form is open waits for the next distribution
  Offer = Struct.new(:cash, :tax, :receipts, :upto, keyword_init: true) do
    def any? = cash.positive?
  end

  # Interest, fees and money after a write-off in one receipt, in the loan's currency. Its matches should be loaded
  def self.income_of(receipt)
    # Forgiven, added to the loan or swapped: no money came in
    return 0.to_d if receipt.non_cash?
    return receipt.gross_cents if receipt.kind == "recovery"

    receipt.loan_receipt_matches.sum(0.to_d) { |match| match.interest_cents + match.fee_cents }
  end

  # Marks the receipts a new distribution pays out, unless its income doesn't cover them: choosing sold investments on the
  # form replaces the income, and the interest would then be lost. The caller has authorized the distribution
  # @return [Boolean] whether they were marked
  def self.claim(distribution, upto:, user:)
    LoanReceipt.transaction do
      # Two people saving at once: the second finds nothing left
      distribution.fund.lock!
      interest = new(distribution.fund, user:)
      offer = interest.offer(upto:)
      next false unless offer.any? && distribution.income_cents.to_d >= offer.cash

      interest.available(upto:).update_all(capital_distribution_id: distribution.id)
      true
    end
  end

  def initialize(fund, user:)
    @fund = fund
    @user = user
  end

  # @return [Offer] in the fund's currency, at the rate of the day each receipt came in
  def offer(upto: nil)
    receipts = available(upto:).preload(:loan_receipt_matches).select { |receipt| self.class.income_of(receipt).positive? }
    cash = receipts.sum(0.to_d) { |receipt| convert(receipt, [self.class.income_of(receipt) - receipt.tax_cents, 0].max) }
    tax = receipts.sum(0.to_d) { |receipt| convert(receipt, receipt.tax_cents) }
    Offer.new(cash:, tax:, receipts: receipts.size, upto: receipts.map(&:id).max)
  end

  # Live receipts not in a distribution, or in one that was deleted since
  def available(upto: nil)
    receipts = LoanReceipt.live.cash.where(loan_id: LoanPolicy::Scope.new(@user, Loan).resolve.where(fund_id: @fund.id).reselect("loans.id"))
    used = receipts.where(capital_distribution_id: CapitalDistribution.where(fund_id: @fund.id).select(:id))
    receipts = receipts.where.not(id: used.pluck(:id))
    upto ? receipts.where(id: ..upto.to_i) : receipts
  end

  private

  def convert(receipt, cents) = (cents * (receipt.exchange_rate || 1)).round
end
