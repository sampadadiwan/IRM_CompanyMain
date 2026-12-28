# frozen_string_literal: true

# The scenarios saved on the user's funds and what each one came to (list_fund_scenarios). Reads what was computed and stored: it never
# runs, changes or publishes a scenario.
#
# Two kinds are recorded, and they do not hold the same things:
#   Scenario Studio      assumptions in order, the fund before and after, and whether the result still matches the assumptions
#   Portfolio scenario   the older screen: planned purchases and sales, and only the result with them in
class FundScenarioListing
  STUDIO = "Scenario Studio"
  OLDER = "Portfolio scenario"
  METRICS = %w[irr moic dpi rvpi tvpi].freeze
  # Everything but the cash flows, which are wide and are not read out
  RESULT_COLUMNS = %i[id fund_scenario_id fund_id entity_id status error_message horizon_date base_metrics scenario_metrics steps warnings computed_at inputs_digest].freeze
  MAX_ASSUMPTIONS = 10

  # @param user [User]
  # @param fund_ids [Array<Integer>, nil]
  # @param name [String, nil] part of the scenario's name
  # @param limit [Integer]
  def initialize(user:, limit:, fund_ids: nil, name: nil)
    @user = user
    @fund_ids = Array(fund_ids).compact
    @name = name.to_s.squish.presence
    @limit = limit
  end

  # @return [Hash] { rows:, limited: }, the most recently changed first
  def call
    # One more than asked for from each, to know whether there are more
    found = [FundScenario, PortfolioScenario].flat_map { |model| scenarios(model).to_a }.sort_by { |scenario| [scenario.updated_at, scenario.id] }.reverse
    shown = found.first(@limit)
    studio, older = shown.partition { |scenario| scenario.is_a?(FundScenario) }
    load_studio(studio)
    load_older(older)
    # Steps and companies only when one scenario is asked about: twenty scenarios of forty companies is not an answer
    rows = shown.map { |scenario| scenario.is_a?(FundScenario) ? studio_row(scenario, detail: shown.one?) : older_row(scenario, detail: shown.one?) }
    { rows:, limited: found.size > @limit }
  end

  private

  # On top of each model's own policy, only funds the user may open. A sub-select: two access rights on a fund do not make two rows
  def scenarios(model)
    allowed = Pundit.policy_scope(@user, model).unscope(:order).select(:id)
    scope = model.where(id: allowed, fund_id: Pundit.policy_scope(@user, Fund).unscope(:order).select(:id))
    scope = scope.where(fund_id: @fund_ids) if @fund_ids.any?
    scope = scope.where("#{model.table_name}.name LIKE ?", "%#{model.sanitize_sql_like(@name)}%") if @name
    scope.includes(:fund).order(updated_at: :desc, id: :desc).limit(@limit + 1)
  end

  # Assumptions and the newest good result of each scenario, in a fixed number of reads
  def load_studio(scenarios)
    ActiveRecord::Associations::Preloader.new(records: scenarios, associations: { assumptions: %i[portfolio_company fund] }).call if scenarios.any?
    ids = FundScenarioResult.where(fund_scenario_id: scenarios.map(&:id))
    # An assumption changed and changed back uses its first result again, so the newest is not always the one that matches
    @digests = scenarios.to_h { |scenario| [scenario.id, scenario.inputs_digest] }
    # Two scenarios with the same assumptions share a digest: each is matched with its own
    matching = ids.where(status: "ok", inputs_digest: @digests.values).order(:id).pluck(:fund_scenario_id, :inputs_digest, :id)
                  .select { |scenario_id, digest, _id| @digests[scenario_id] == digest }.to_h { |scenario_id, _digest, id| [scenario_id, id] }
    good = ids.where(status: "ok").group(:fund_scenario_id).maximum(:id).merge(matching).values
    last = ids.group(:fund_scenario_id).maximum(:id).values
    results = FundScenarioResult.where(id: good | last).select(*RESULT_COLUMNS).to_a
    @good = results.select { |result| good.include?(result.id) }.index_by(&:fund_scenario_id)
    @last = results.select { |result| last.include?(result.id) }.index_by(&:fund_scenario_id)
  end

  def load_older(scenarios)
    ActiveRecord::Associations::Preloader.new(records: scenarios, associations: { scenario_investments: %i[portfolio_company fund] }).call if scenarios.any?
  end

  def studio_row(scenario, detail:)
    result = @good[scenario.id]
    enabled = scenario.assumptions.select(&:enabled)
    row = common(scenario, STUDIO, "/fund_scenarios/#{scenario.id}").merge(
      status: scenario.status, as_of: scenario.as_of_date&.iso8601, assumption_count: enabled.size, assumptions: said(enabled) { |item| "#{item.kind_label} #{item.target_label}: #{item.summary}" },
      # Measured on the latest date an assumption reaches, which is not the day the actual figures are taken
      measured_on: result&.horizon_date&.iso8601, computed_on: result&.computed_at&.to_date&.iso8601, **metrics(result), **held(result), up_to_date: (current?(scenario, result) if result),
      note: studio_note(scenario, result)
    )
    detail && result ? row.merge(steps: steps(result), companies: companies(result), sale_price_and_date_grid: grid(scenario)).compact : row
  end

  def common(scenario, source, link)
    { id: scenario.id, name: scenario.name, source:, fund: scenario.fund&.name, fund_id: scenario.fund_id, last_changed_on: scenario.updated_at.to_date.iso8601, view_link: link }
  end

  # Each figure before and after, and what the scenario does to it
  def metrics(result)
    METRICS.each_with_object({}) do |name, row|
      before = result&.base_fund&.dig(name)&.to_f&.round(2)
      after = result&.scenario_fund&.dig(name)&.to_f&.round(2)
      label = label_of(name)
      row[:"actual_#{label}"] = before
      row[:"scenario_#{label}"] = after
      row[:"change_in_#{label}"] = before && after ? (after - before).round(2) : nil
    end
  end

  # The IRR on the scenario's day if nothing but time passed. Set against today's, a follow-on that adds 0.11 points read as one that costs 2.4 (Dec 28, 2026).
  # Only where the days pass once, before the first assumption: with several, no one step is "holding"
  def held(result)
    steps = Array(result&.steps)
    waits = steps.select { |step| step["kind"] == "time" }
    irr = steps.first.dig("fund", "irr")&.to_f&.round(2) if waits.one? && steps.first == waits.first
    after = result&.scenario_fund&.dig("irr")&.to_f&.round(2)
    irr && after ? { irr_percent_if_only_held_until_then: irr, irr_points_from_the_assumptions: (after - irr).round(2) } : {}
  end

  def label_of(name) = name == "irr" ? "irr_percent" : name

  def current?(scenario, result) = result.inputs_digest == @digests[scenario.id]

  def studio_note(scenario, result)
    # A run older than the figures shown says nothing about them
    last = @last[scenario.id]
    last = nil if last && result && last.id <= result.id
    [("It has not been computed yet." if result.nil? && last.nil?),
     ("The last run failed: #{last.error_message.to_s.truncate(200)}" if last&.status == "failed"),
     ("The last run has not finished." if last&.pending?),
     ("The assumptions have changed since this was computed: say these figures are out of date." if result && !current?(scenario, result)),
     *Array(result&.warnings)].compact.join(" ").presence
  end

  # What the fund stands at after each assumption, in the order they are applied
  def steps(result)
    Array(result.steps).map { |step| { after: step["label"], **METRICS.to_h { |name| [label_of(name).to_sym, step.dig("fund", name)&.to_f&.round(2)] } } }
  end

  # The grid on the scenario's page: the fund's IRR if the exit were at another price or on another day. Left out where none was worked out
  def grid(scenario)
    saved = scenario.sensitivity.to_h
    return if saved["values"].blank? || saved["base_irr"].nil?

    prices = saved["rows"].map { |value| ApplicationController.helpers.scenario_sensitivity_row_label(saved["basis"], value, scenario.fund) }
    of_cost = " cost" if saved["basis"] == "multiple_of_cost"
    days = saved["cols"].each_with_index.map do |day, column|
      irrs = saved["values"].pluck(column)
      beats = irrs.index { |irr| irr && irr > saved["base_irr"] }
      { sold_on: day, irr_percent_at_each_price: prices.zip(irrs).map { |price, irr| "#{price}#{of_cost}: #{irr || 'none'}" }.join(", "),
        lowest_price_shown_that_beats_actual_irr: beats ? "#{prices[beats]}#{of_cost}" : "none of those shown" }
    end
    { actual_irr_percent: saved["base_irr"], worked_out_on: saved["computed_at"].to_s.first(10), days: }
  end

  # The companies an assumption touches
  def companies(result)
    result.scenario_companies.select { |_id, company| company["changed"] }.map do |id, company|
      before = result.base_companies[id] || {}
      { portfolio_company: company["name"], actual_irr_percent: before["irr"]&.to_f&.round(2), scenario_irr_percent: company["irr"]&.to_f&.round(2),
        actual_moic: before["moic"]&.to_f&.round(2), scenario_moic: company["moic"]&.to_f&.round(2) }
    end
  end

  def older_row(scenario, detail:)
    figures = scenario.calculations.to_h.with_indifferent_access
    deals = scenario.scenario_investments.sort_by { |deal| [deal.transaction_date, deal.id] }
    row = common(scenario, OLDER, "/portfolio_scenarios/#{scenario.id}").merge(
      status: figures.empty? ? "not run" : "run", as_of: deals.last&.transaction_date&.iso8601, assumption_count: deals.size, assumptions: said(deals) { |deal| deal_words(deal) },
      measured_on: nil, computed_on: nil, **metrics(nil), scenario_irr_percent: figures[:xirr]&.to_f, **%w[moic dpi rvpi tvpi].to_h { |name| [:"scenario_#{name}", figures[name]&.to_f] },
      # Neither the inputs nor the time of the run are kept: only a deal edited later shows that a result is old
      up_to_date: (false if edited_after?(scenario, deals, figures)), note: older_note(scenario, deals, figures)
    )
    detail ? row.merge(companies: older_companies(figures)) : row
  end

  def deal_words(deal)
    price = Money.new(deal.price_cents, deal.fund.currency).format
    "#{deal.quantity.positive? ? 'Buy' : 'Sell'} #{ApplicationController.helpers.number_with_delimiter(deal.quantity.abs.to_d.round(2).to_s('F').sub(/\.0+\z/, ''))} units of #{deal.portfolio_company&.investor_name} at #{price} on #{I18n.l(deal.transaction_date)}"
  end

  def edited_after?(scenario, deals, figures) = figures.any? && deals.any? { |deal| deal.updated_at > scenario.updated_at }

  def older_note(scenario, deals, figures)
    return "It has not been run, so it has no figures." if figures.empty?
    return "A planned deal was changed after this was run: say these figures are out of date." if edited_after?(scenario, deals, figures)

    "The figures without the scenario were not kept, and nor was the day it was run: it may be out of date."
  end

  def older_companies(figures)
    rows = JSON.parse(figures[:portfolio_company_metrics].presence || "{}")
    rows.values.map { |company| { portfolio_company: company["name"], scenario_irr_percent: company["xirr"]&.to_f, scenario_moic: company["moic"]&.to_f } }
  rescue JSON::ParserError
    []
  end

  # The first few in words; how many there are is assumption_count
  def said(items, &)
    words = items.first(MAX_ASSUMPTIONS).map(&)
    words << "and #{items.size - MAX_ASSUMPTIONS} more" if items.size > MAX_ASSUMPTIONS
    words.join("; ").presence
  end
end
