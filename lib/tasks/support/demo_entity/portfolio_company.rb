class DemoEntity
  # A portco_demo company (12 consistent quarters of KPIs, half-yearly prices, PDFs) bought when THIS story says it was,
  # instead of every company being bought on one day. Prices before the purchase are dropped — the fund did not hold it.
  class PortfolioCompany < PortcoDemo::Company
    # Period PDFs (update, board minutes, deck) only for the latest quarters: 3 files x 12 quarters x 8 companies adds
    # minutes to the seed and nothing to the demo
    DOCUMENT_QUARTERS = 4

    # stake: share of the company bought; reprice: optional ->(date, per_share) to bend the price path (mark-down, write-off);
    # last_priced: no valuation after this date (a stale mark)
    def initialize(profile_index:, units:, today:, bought_on:, stake:, reprice: nil, last_priced: nil, changes: {}, seed: nil)
      super(profile_index:, round: 0, units:, today:, us_docs: false, changes:, seed:)
      @stake = stake
      before, after = @valuations.partition { |v| v[:date] < bought_on }
      # Entry at the last known price; before the first one, at a 15% discount to it
      @entry_price = (before.any? ? before.last[:per_share] : after.first[:per_share] * 0.85).round(2)
      @investment_date = bought_on
      @valuations = after.reject { |v| last_priced && v[:date] > last_priced }.map do |v|
        price = reprice ? reprice.call(v[:date], v[:per_share]).round(2) : v[:per_share]
        v.merge(per_share: price, equity_value: (price * v[:shares]).round)
      end
    end

    def fund_purchase = { shares: (profile[:shares] * @stake).round, per_share: @entry_price }

    def report_documents(quarter)
      quarters.last(DOCUMENT_QUARTERS).include?(quarter) ? super : []
    end
  end
end
