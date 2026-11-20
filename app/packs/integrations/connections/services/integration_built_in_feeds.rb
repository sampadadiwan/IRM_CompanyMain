# The market data feeds a firm runs, shown read-only on the Integrations page with their latest
# run (design D15). Which feeds run is decided exactly as FxFeedJob / PriceFeedJob decide it; status
# comes from market_data_runs. Nothing here changes how the feeds work.
# Worked examples H19, E39–E43, X18 (business-rules § 6).
class IntegrationBuiltInFeeds
  Feed = Data.define(:kind, :provider, :label, :schedule, :run, :off) do
    # E40 — never run; E43 — a failed run never shows the raw error (it can hold URLs); off — the
    # firm has the market data feature but no feed of this kind switched on in Market Data settings
    def status_label
      return "Not switched on" if off
      return "Not run yet" unless run

      { "ok" => "Healthy", "partial" => "Partial", "empty" => "No data", "failed" => "Failed",
        "running" => "Running" }.fetch(run.status, run.status.to_s.capitalize)
    end

    def badge
      return "secondary" if off || run.nil?

      { "ok" => "success", "partial" => "warning", "empty" => "warning", "failed" => "danger" }.fetch(run.status, "secondary")
    end

    def detail
      return nil unless run

      case run.status
      when "ok" then run.loaded_count.positive? ? "#{run.loaded_count} loaded" : nil
      when "partial" then "#{run.missing_items.size} missing"
      when "empty" then "nothing loaded"
      when "failed" then "provider unavailable"
      end
    end

    # E42 — partial, empty and failed runs count towards "need attention"
    def needs_attention?
      run.present? && run.needs_attention?
    end
  end

  PROVIDER_LABELS = { "ecb" => "ECB", "nse" => "NSE", "bse" => "BSE", "amfi" => "AMFI", "nse_fo" => "NSE" }.freeze
  KIND_LABELS = { "fx" => "FX rates", "prices" => "Prices", "fno" => "F&O", "corp_actions" => "Corporate actions" }.freeze
  SCHEDULES = {
    "fx" => "Weekdays, after ECB publishes (~16:00 CET)",
    "prices" => "Weekdays, after market close (~19:00 IST)",
    "fno" => "Weekdays, after market close (~19:00 IST)",
    "corp_actions" => "Weekdays, after market close (~19:00 IST)"
  }.freeze

  def self.for(entity)
    new(entity).feeds
  end

  def initialize(entity)
    @entity = entity
    @perms = entity.permissions
  end

  def feeds
    pairs = selected_pairs
    latest = pairs.empty? ? {} : latest_runs(pairs)
    feeds = pairs.map do |kind, provider|
      Feed.new(kind:, provider:, label: "#{PROVIDER_LABELS.fetch(provider, provider.upcase)} · #{KIND_LABELS.fetch(kind)}",
               schedule: SCHEDULES.fetch(kind), run: latest[[kind, provider]], off: false)
    end
    feeds + switched_off(pairs)
  end

  private

  # E39 — only the feeds the firm has switched on (rules mirror FxFeedJob / PriceFeedJob)
  def selected_pairs
    setting = MarketDataSetting.find_by(entity_id: @entity.id, fund_id: nil)
    return [] unless setting

    pairs = []
    pairs += Array(setting.fx_providers).map { |p| ["fx", p.to_s] } if @perms.enable_market_rates? && setting.fx_feed_enabled
    if @perms.enable_market_prices? && setting.price_feed_enabled
      providers = Array(setting.price_providers).map(&:to_s)
      pairs += (providers & PriceFeedJob::INSTRUMENT_PROVIDERS).map { |p| ["prices", p] }
      pairs << %w[fno nse_fo] if providers.include?("nse_fo") && @perms.enable_derivatives?
      pairs << %w[corp_actions nse] if providers.include?("nse")
    end
    pairs
  end

  # A market data feature the firm has, with none of its feeds switched on: still shown, as off
  def switched_off(pairs)
    kinds = pairs.map(&:first)
    off = []
    off << "fx" if @perms.enable_market_rates? && kinds.exclude?("fx")
    off << "prices" if @perms.enable_market_prices? && kinds.exclude?("prices")
    off.map do |kind|
      Feed.new(kind:, provider: "none", label: KIND_LABELS.fetch(kind), schedule: SCHEDULES.fetch(kind), run: nil, off: true)
    end
  end

  # Two queries for all feeds: the latest run id per (kind, provider), then those rows. X18 —
  # scoped to this entity only.
  def latest_runs(pairs)
    ids = MarketDataRun.where(entity_id: @entity.id, kind: pairs.map(&:first).uniq)
                       .group(:kind, :provider).maximum(:id).values
    MarketDataRun.where(id: ids).select(:id, :kind, :provider, :run_date, :status, :loaded_count, :missing)
                 .index_by { |run| [run.kind, run.provider] }
  end
end
