# One dated cash flow in a scenario ledger, in fund-currency cents (LP perspective for the fund,
# fund perspective for a portfolio company). source: :actual | :scenario | :terminal.
# group_size > 1 when several actual flows of one type on one date were combined (FundScenarioFlows.compact).
FundScenarioFlow = Struct.new(:date, :amount, :label, :source, :group_size, keyword_init: true)
