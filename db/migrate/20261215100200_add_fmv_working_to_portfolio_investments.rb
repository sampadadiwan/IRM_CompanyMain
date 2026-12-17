# PF-G1 / D-PF1: store the rate and date behind each buy's fmv_cents.
# One add_column per statement, end of table, no index, no FK: each is INSTANT on MySQL 8.4.
# fmv_exchange_rate_id has no FK because derived exchange-rate rows are updated in place,
# so fmv_exchange_rate keeps the rate actually used (same precision as exchange_rates.rate).
class AddFmvWorkingToPortfolioInvestments < ActiveRecord::Migration[8.1]
  def change
    add_column :portfolio_investments, :fmv_as_of, :date
    add_column :portfolio_investments, :fmv_exchange_rate_id, :bigint
    add_column :portfolio_investments, :fmv_exchange_rate, :decimal, precision: 20, scale: 8
  end
end
