# PF-G3: the nightly "fair value due" recompute. Three things change a holding's fair value with nobody
# pressing anything, and no save fires for them:
#   (a) a price dated in the future reaches its date,
#   (b) a rate whose as_of was in the future reaches its date,
#   (c) a rate is edited in place, or a feed rate is updated in place (the rate row keeps its id).
# Rate creates, rate uploads, the price feed's new rows and a price save already recompute at the time.
# The window is today - 3 .. today so a weekend or one missed night is covered; recomputing is idempotent
# and nothing stores a last-run time. Only instruments with a price in the window and held buys
# (net_quantity > 0) are touched.
# B4 review item 5: the rate side recomputes the held buys here on :low, not by enqueuing one
# ExchangeRatePortfolioInvestmentJob per pair on :serial; only a rate that came into effect overnight (created
# before its as_of) or was changed in place counts, since a rate saved on its own as_of day already recomputed.
# B4 review item 6: buys whose stored rate is a derived rate built from a changed rate are recomputed too.
# B4 review item 4: one fund, rate or investment that fails is logged and skipped; the rest still run.
# ActiveRecord::Deadlocked is re-raised so ApplicationJob's retry_on runs the job again.
# Runs at 00:20 IST (18:50 UTC) for IN and 04:50 UTC for US (see config/initializers/sidekiq.rb), before
# TrackingCurrencyJob, which writes the
# same fields (PF-G1).
class FairValueDueJob < ApplicationJob
  queue_as :low

  WINDOW_DAYS = 3

  def perform(today = Time.zone.today)
    window = (today - WINDOW_DAYS)..today

    Chewy.strategy(:sidekiq) do
      recompute_for_due_prices(window)
      recompute_for_due_rates(window)
    end
    nil
  end

  # The instruments and held buys a run for this window would touch (the runner and the feature read it)
  def self.due_instrument_ids(window)
    # Default scope drops synthetic prices; the date column is indexed (idx_latest_valuation)
    Valuation.where(valuation_date: window).unscope(:order).distinct.pluck(:investment_instrument_id).compact
  end

  def self.held_buys(instrument_ids)
    PortfolioInvestment.buys.where(investment_instrument_id: instrument_ids).where("portfolio_investments.net_quantity > 0")
  end

  # Rates that changed what a holding is worth in the window: came into effect overnight (as_of in the window and
  # created before that day began), or were changed in place (updated_at in the window and after created_at).
  # Derived rows are rewritten by the resolver itself while it works; they are never a cause.
  def self.due_rates(window)
    real = ExchangeRate.where.not(source: "derived")
    came_into_effect = real.where(as_of: window).where("exchange_rates.created_at < exchange_rates.as_of")
    changed_in_place = real.where(updated_at: window.first.beginning_of_day..window.last.end_of_day)
                           .where("exchange_rates.updated_at > exchange_rates.created_at")
    came_into_effect.or(changed_in_place).unscope(:order)
  end

  # B4 review round 2, item 3: rates created in the window and already in effect (as_of <= today). The creating
  # callback only recomputes buys whose instrument and fund currencies are exactly the rate's pair, so a fund that
  # accepts derived rates (reverse or cross through the pivot) and holds other currencies was never recomputed.
  # Round 3: only rates created in the last 3 days (two days back, so one missed night is covered), so each feed rate
  # is handled a few times rather than on every night of the 4-day window.
  def self.new_rates(window)
    ExchangeRate.where.not(source: "derived")
                .where(created_at: (window.last - 2).beginning_of_day..window.last.end_of_day)
                .where(as_of: ..window.last).unscope(:order)
  end

  # { fund_id => [currencies] } for funds that accept derived rates and would use one of these rates; one entry per fund
  def self.derived_funds_by_currency(rates)
    # Rates of one pair, source and owner pick the same funds: look each up once
    rates.uniq { |r| [r.entity_id, r.from, r.to, r.source, r.owner_type, r.owner_id] }.each_with_object({}) do |rate, by_fund|
      ExchangeRatePortfolioInvestmentJob.accepting_fund_ids(rate).each do |fund_id|
        (by_fund[fund_id] ||= Set.new).merge([rate.from, rate.to])
      end
    end.select { |fund_id, _| SourcePolicy.for(Fund.find(fund_id)).derived? }
  end

  # The held buys of one fund whose instrument currency or fund currency is one of the new rates' currencies.
  # Round 3: same-currency buys (instrument currency = fund currency) need no rate, so no rate can change them.
  def self.derived_held_buys(fund_id, currencies)
    held_buys_scope = PortfolioInvestment.buys.where(fund_id:).where("portfolio_investments.net_quantity > 0")
                                         .joins(:investment_instrument, :fund)
                                         .where("investment_instruments.currency <> funds.currency")
    held_buys_scope.where(investment_instruments: { currency: currencies.to_a }).or(held_buys_scope.where(funds: { currency: currencies.to_a }))
  end

  private

  # PF-G3 (a): recompute each fund's held buys of the due instruments, as FundFairValueRecomputeJob does
  def recompute_for_due_prices(window)
    instrument_ids = self.class.due_instrument_ids(window)
    return if instrument_ids.empty?

    held = self.class.held_buys(instrument_ids)
    held.unscope(:order).distinct.pluck(:fund_id).each do |fund_id|
      guarded("fund #{fund_id} prices") { FairValueRecomputer.call(held.where(fund_id:), label: "FairValueDueJob fund #{fund_id}") }
    end
  end

  # PF-G3 (b), (c) and review item 6
  def recompute_for_due_rates(window)
    rates = self.class.due_rates(window).to_a
    return if rates.empty?

    # Buys in the changed rates' pairs, once per (entity, pair, set of funds that accept it)
    rates.each_with_object({}) do |rate, seen|
      fund_ids = ExchangeRatePortfolioInvestmentJob.accepting_fund_ids(rate).sort
      next if seen[[rate.entity_id, rate.from, rate.to, fund_ids]]

      seen[[rate.entity_id, rate.from, rate.to, fund_ids]] = true
      guarded("rate #{rate.id}") do
        FairValueRecomputer.call(ExchangeRatePortfolioInvestmentJob.portfolio_investments_for(rate, held_only: true), label: "FairValueDueJob rate #{rate.id}")
      end
    end

    # Item 3: new rates also reach funds that accept derived rates and hold other currencies
    recompute_for_new_rates_in_derived_funds(window)

    # Buys priced through a derived rate built from a changed rate
    rates.group_by(&:entity_id).each do |entity_id, entity_rates|
      guarded("entity #{entity_id} derived rates") do
        FairValueRecomputer.call(FairValueRecomputer.buys_on_rates(entity_id, entity_rates.map(&:id)), label: "FairValueDueJob entity #{entity_id}")
      end
    end
  end

  def recompute_for_new_rates_in_derived_funds(window)
    new_rates = self.class.new_rates(window).to_a
    return if new_rates.empty?

    new_rates.group_by(&:entity_id).each do |entity_id, entity_rates|
      self.class.derived_funds_by_currency(entity_rates).each do |fund_id, currencies|
        guarded("entity #{entity_id} fund #{fund_id} new rates") do
          FairValueRecomputer.call(self.class.derived_held_buys(fund_id, currencies), label: "FairValueDueJob fund #{fund_id} new rates")
        end
      end
    end
  end

  # One failure is logged and the next unit still runs. Result failures (a PI that would not save) are logged too.
  def guarded(what)
    result = yield
    Rails.logger.warn "FairValueDueJob #{what}: #{result.failed} not recomputed, first: #{result.first_error}" if result&.failures?
  rescue ActiveRecord::Deadlocked
    raise
  rescue StandardError => e
    Rails.logger.error "FairValueDueJob #{what}: #{e.class} #{e.message}"
  end
end
