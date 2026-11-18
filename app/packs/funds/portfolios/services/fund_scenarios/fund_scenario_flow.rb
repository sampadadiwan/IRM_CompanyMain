# One dated cash flow in a scenario ledger, in fund-currency cents (LP perspective for the fund,
# fund perspective for a portfolio company). source: :actual | :scenario | :terminal
FundScenarioFlow = Struct.new(:date, :amount, :label, :source, keyword_init: true)
