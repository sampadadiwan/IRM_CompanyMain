# Steps for features/funds/portfolio/portfolio_snapshot.feature: the batch / cached paths against the per-holding ones.

def snapshot_check_date(text)
  case text
  when "today" then Time.zone.today
  when "last quarter end" then Time.zone.today.beginning_of_quarter - 1.day
  else Date.parse(text)
  end
end

# The value, or the error class when the path raises (a holding with no valuation raises both ways)
def snapshot_outcome
  yield
rescue StandardError => e
  e.class
end

Then('the snapshot check has a holding with a converted quantity') do
  parts = AggregatePortfolioInvestment.net_quantity_parts_by_id(@fund.aggregate_portfolio_investments.to_a, Time.zone.today)
  expect(parts.values.any? { |p| p[:converted_qty].to_d.positive? }).to be(true)
end

Then('the batch quantities and FMV of every holding match the per-holding path on {string}') do |text|
  date = snapshot_check_date(text)
  apis = @fund.reload.aggregate_portfolio_investments.to_a
  expect(apis.size).to be >= 2
  batch = AggregatePortfolioInvestment.net_quantity_parts_by_id(apis, date)
  FxRateResolver.with_cache do
    PriceResolver.with_cache do
      calc = FundPortfolioCalcs.new(@fund, date)
      apis.each do |api|
        expect(batch[api.id]).to eq(api.net_quantity_parts(date)), "holding #{api.id} quantities on #{date}"
        old = snapshot_outcome { api.fmv_on_date(date) }
        expect(snapshot_outcome { calc.send(:holding_fmv_cents, api) }).to eq(old), "holding #{api.id} FMV on #{date}"
      end
      # The fund total the ratios use
      old_total = snapshot_outcome { apis.sum { |api| api.fmv_on_date(date) } }
      expect(snapshot_outcome { FundPortfolioCalcs.new(@fund, date).fmv_on_date }).to eq(old_total)
    end
  end
end

Then('a valuation saved during a cached price run is seen by the next lookup') do
  api = @fund.aggregate_portfolio_investments.first
  args = { instrument: api.investment_instrument, owner: api.portfolio_company, as_of: Time.zone.today, policy: SourcePolicy.for(@fund) }
  PriceResolver.with_cache do
    first = PriceResolver.lookup(**args)
    # Same instrument and owner, today, a different price: the newest valuation wins
    newer = FactoryBot.build(:valuation, entity: @entity, owner: api.portfolio_company, investment_instrument: api.investment_instrument,
                                         valuation_date: Time.zone.today, per_share_value_cents: first.value_cents + 500)
    newer.source = first.source if newer.respond_to?(:source=)
    first.valuation.destroy!
    newer.save!
    expect(PriceResolver.lookup(**args).valuation.id).to eq(newer.id)
  end
end
