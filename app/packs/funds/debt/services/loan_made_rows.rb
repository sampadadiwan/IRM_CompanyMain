# Which purchases, sales and income rows on the investment screens were made by a loan, so those screens can show them as
# view-only: changing one there would leave the loan and the holding disagreeing. Per request (or job), so a long list
# asks once per fund, and a firm with no loans asks one small question.
# Worked examples X20, H57 — openspec/changes/debt-fund-management/business-rules.md
class LoanMadeRows < ActiveSupport::CurrentAttributes
  # What each screen says when it refuses, and what to do instead. The same words on the form, the tooltip and a direct request
  SALE_REFUSED = "This investment is a loan, so a sale can't be recorded here: the loan and this holding would disagree. " \
                 "Use Record receipt on the loan. It records the principal repaid and makes the sale for you".freeze
  PURCHASE_REFUSED = "This investment is a loan, so a purchase can't be recorded here: the loan and this holding would disagree. " \
                     "Use Record draw on the loan. It records the money lent and makes the purchase for you".freeze
  CONVERT_REFUSED = "The chosen instrument is a loan in this fund, so nothing can be converted into it: a loan's holding grows only when money is lent. " \
                    "Choose another instrument, or use Record draw on the loan if money was lent".freeze
  ADJUST_REFUSED = "This instrument is a loan, so its units can't be split or combined: they follow the money lent. " \
                   "To change what is owed or the terms, use Change terms on the loan. To fix a wrong draw, use Correct beside it".freeze
  DELETE_REFUSED = "It can't be deleted while a loan uses it: the fund's holding would disappear, but the loan would still show money owed. " \
                   "A loan with nothing lent can be deleted first, from the loan's page".freeze
  MERGE_REFUSED = "%<name>s has a loan, so it can't be merged into another stakeholder: the holding would move but the loan wouldn't, and repayments couldn't find it. " \
                  "To combine the two, merge the other stakeholder into %<name>s instead".freeze

  # Raised by Investor.merge, so the job can tell the person who asked
  class MergeRefused < StandardError; end

  attribute :lending_funds, :rows

  class << self
    # @param row [PortfolioInvestment, PortfolioCashflow] also decorated, as lists hand rows over, so asked by model_name
    def made?(row)
      return false unless row.persisted? && lends?(row)

      rows_of(row.fund_id).fetch(row.model_name.name).include?(row.id)
    end

    # Does any loan of the firm use this instrument, or lend to this borrower? Closed loans count: their history needs both
    def used_by_loan?(record)
      key = record.is_a?(Investor) ? :portfolio_company_id : :investment_instrument_id
      record.persisted? && Loan.exists?(key => record.id)
    end

    def merge_refused(borrower) = format(MERGE_REFUSED, name: borrower.investor_name)

    # The draw, receipt or write-off that made this row, or nil
    def maker_of(row)
      return unless made?(row)

      if row.model_name.name == "PortfolioCashflow"
        LoanReceipt.live.find_by(portfolio_cashflow_id: row.id)
      else
        LoanDraw.of_purchase(row) || LoanReceipt.live.find_by(portfolio_investment_id: row.id) || LoanCreditDecision.find_by(portfolio_investment_id: row.id)
      end
    end

    # Every purchase and sale these loans made, read afresh
    # @param loans [Integer, ActiveRecord::Relation] loan ids
    def investment_ids(loans)
      [LoanDraw.where(loan_id: loans), LoanReceipt.live.where(loan_id: loans), LoanCreditDecision.where(loan_id: loans)]
        .flat_map { |made| made.where.not(portfolio_investment_id: nil).pluck(:portfolio_investment_id) }
    end

    # The loan whose holding this is, or nil. A fund has at most one loan per instrument
    def loan_for(row)
      return unless row.fund_id && row.investment_instrument_id

      Loan.find_by(fund_id: row.fund_id, investment_instrument_id: row.investment_instrument_id)
    end

    private

    def lends?(row)
      self.lending_funds ||= {}
      # By the loans themselves, not the firm's switch: rows stay locked if loans are switched off later
      (lending_funds[row.entity_id] ||= Loan.where(entity_id: row.entity_id).distinct.pluck(:fund_id)).include?(row.fund_id)
    end

    def rows_of(fund_id)
      self.rows ||= {}
      rows[fund_id] ||= begin
        loans = Loan.where(fund_id:).select(:id)
        income = LoanReceipt.live.where(loan_id: loans).where.not(portfolio_cashflow_id: nil).pluck(:portfolio_cashflow_id)
        { "PortfolioInvestment" => investment_ids(loans).to_set, "PortfolioCashflow" => income.to_set }
      end
    end
  end
end
