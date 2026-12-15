module AllocationReview
  # The kinds of record a fund's formulas read besides other entries, as data: how a rule's text names them, the
  # date and the amount that count, and the page to open. A rule that reads a new kind of record needs one more
  # line here and nothing else.
  module RecordKinds
    # what    the name a fund manager knows them by
    # model   the record
    # read_as how a rule's text reads them. \b keeps "for_portfolio_investments", which filters entries, out
    # date    the day that decides which period a record falls in
    # amount  what is added up when the rule names no column of the record
    # money   false when the amount is a number of units or a rate
    # folio   the column that leads to the folio, when a record belongs to one
    # owner   the column that says whose record it is, for records that can be entered twice (GapRecords)
    # part_of the call or distribution a record is one investor's share of, and the column that names it
    # path    the record's page
    Kind = Struct.new(:what, :model, :read_as, :date, :amount, :money, :folio, :owner, :part_of, :path, keyword_init: true) do
      def klass = model.constantize
      def read_by?(text) = read_as.match?(text.to_s)

      # The columns the rule's own text names, else the usual one
      def amounts_in(text)
        named = text.to_s.scan(/\b[a-z_]+_cents\b|\bquantity\b|\brate\b/).uniq & klass.column_names
        # A money record is matched and added up on money only: its quantity or rate is not an amount in paise
        named = named.grep(/_cents\z/) if money
        named.presence || [amount.to_s]
      end
    end

    ALL = [
      Kind.new(what: "Investor payments received", model: "CapitalRemittancePayment", read_as: /\bcapital_remittance_payments\b|\bCapitalRemittancePayment\b/,
               date: :payment_date, amount: :amount_cents, money: true, owner: :capital_remittance_id, path: "capital_remittance_payments"),
      Kind.new(what: "Amounts called", model: "CapitalRemittance", read_as: /\bcapital_remittances\b|\bCapitalRemittance\b/,
               date: :remittance_date, amount: :call_amount_cents, money: true, folio: :capital_commitment_id, owner: :capital_commitment_id, part_of: %i[capital_call name], path: "capital_remittances"),
      Kind.new(what: "Distribution payments", model: "CapitalDistributionPayment", read_as: /\bcapital_distribution_payments\b|\bCapitalDistributionPayment\b/,
               date: :payment_date, amount: :net_payable_cents, money: true, folio: :capital_commitment_id, owner: :capital_commitment_id, part_of: %i[capital_distribution title], path: "capital_distribution_payments"),
      Kind.new(what: "Portfolio investments", model: "PortfolioInvestment", read_as: /\bportfolio_investments?\b|\bPortfolioInvestment\b/,
               date: :investment_date, amount: :amount_cents, money: true, owner: :portfolio_company_id, path: "portfolio_investments"),
      Kind.new(what: "Fund units", model: "FundUnit", read_as: /\bfund_units\b|\bFundUnit\b/,
               date: :issue_date, amount: :quantity, money: false, folio: :capital_commitment_id, path: "fund_units"),
      Kind.new(what: "Folios that joined", model: "CapitalCommitment", read_as: /\bcommitted_amount_cents(?:_before)?\b|@committed_amount\b/,
               date: :commitment_date, amount: :committed_amount_cents, money: true, folio: :id, path: "capital_commitments"),
      # committed_amount_cents_before(date) is the commitment as these changed it
      Kind.new(what: "Commitment adjustments", model: "CommitmentAdjustment", read_as: /\bcommitment_adjustments\b|\bCommitmentAdjustment\b|\bcommitted_amount_cents_before\b/,
               date: :as_of, amount: :amount_cents, money: true, folio: :capital_commitment_id, path: "commitment_adjustments"),
      Kind.new(what: "Exchange rates", model: "ExchangeRate", read_as: /\bexchange_rates?\b|\bExchangeRate\b/,
               date: :as_of, amount: :rate, money: false, path: "exchange_rates")
    ].freeze

    # @param text [String] a rule's text
    def self.read_by(text) = ALL.select { |kind| kind.read_by?(text) }
  end
end
