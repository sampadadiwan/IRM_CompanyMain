# Picks the price a fund uses for a holding on a date — the only place price-source precedence
# lives. Candidates: non-synthetic valuations of the instrument for its owner, on or before the
# date, whose source the fund accepts (manual and cost always; market when chosen). Most recent
# wins; on the same date Manual beats Market and Market beats Cost.
#
# openspec/changes/fund-market-data — design card ⑤.
# Worked examples H7, E38–E41 — openspec/changes/fund-market-data/business-rules.md
class PriceResolver
  Resolution = Struct.new(:valuation, :source, :provider, :as_of, :value_cents, :previous_market_value_cents, keyword_init: true)

  class MissingPrice < StandardError
    def initialize(instrument:, as_of:)
      super("No price for #{instrument.name} on or before #{I18n.l(as_of.to_date)}")
    end
  end

  SOURCE_RANK_SQL = "CASE valuations.source WHEN 'manual' THEN 0 WHEN 'market' THEN 1 ELSE 2 END".freeze

  def self.resolve(instrument:, owner:, as_of:, policy:)
    lookup(instrument:, owner:, as_of:, policy:) || raise(MissingPrice.new(instrument:, as_of:))
  end

  # Memoized per exact arguments inside a with_cache block (a fund-ratio run or a tracking-currency rebuild
  # asks the same instrument / owner / date many times); outside one, every call queries as before.
  def self.lookup(instrument:, owner:, as_of:, policy:)
    key = [instrument.id, owner&.class&.polymorphic_name, owner&.id, as_of.to_date, policy.key]
    cache = Thread.current[:price_resolver_cache]
    return cache[key] if cache&.key?(key)

    result = lookup_uncached(instrument:, owner:, as_of:, policy:)
    cache[key] = result if cache
    result
  end

  # Same shape as FxRateResolver.with_cache: answers reused for the block (re-entrant). Valuation clears it
  # on every save / destroy / rollback, so a price written mid-run is seen at once.
  def self.with_cache
    outer = Thread.current[:price_resolver_cache]
    Thread.current[:price_resolver_cache] ||= {}
    yield
  ensure
    Thread.current[:price_resolver_cache] = outer
  end

  def self.clear_cache
    Thread.current[:price_resolver_cache]&.clear
  end

  def self.lookup_uncached(instrument:, owner:, as_of:, policy:)
    scope = Valuation.where(investment_instrument_id: instrument.id, valuation_date: ..as_of.to_date, source: policy.price_sources)
    scope = scope.where(owner:) if owner
    valuation = scope.order(valuation_date: :desc).order(Arel.sql(SOURCE_RANK_SQL)).first
    return nil unless valuation

    # The valuation was found BY this instrument's id: hand it the instrument the caller already holds, so its
    # currency (Valuation#currency → investment_instrument) doesn't load the same row again
    valuation.association(:investment_instrument).target = instrument if valuation.investment_instrument_id == instrument.id

    Resolution.new(valuation:, source: valuation.source, provider: valuation.provider, as_of: valuation.valuation_date,
                   value_cents: valuation.per_share_value_cents, previous_market_value_cents: previous_market(valuation))
  end

  # The Market price before this one — used for the open-ended NAV's move check (phase 8)
  def self.previous_market(valuation)
    return nil unless valuation.source == "market"

    Valuation.where(investment_instrument_id: valuation.investment_instrument_id, owner: valuation.owner, source: "market")
             .where(valuation_date: ...valuation.valuation_date).order(valuation_date: :desc).pick(:per_share_value_cents)
  end
end
