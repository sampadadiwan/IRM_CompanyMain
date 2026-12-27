# frozen_string_literal: true

# Compares KPIs across portfolio companies, or over time, with the arithmetic done here so that no model has to do it (compare_portfolio_kpis).
#
# Why it exists (Dec 21, 2026): list_portfolio_kpis only lists rows. "Compare revenue across my companies" sent Jarvis 278 rows of every KPI,
# and nothing could answer "who missed budget", "rank by margin", "growth on a year ago" or "who has not reported".
#
# One row per company, KPI and period:
#   value            in the KPI's own unit (KpiUnit), beside unit and currency
#   compared_value   the previous period, the same period a year earlier, or the budget, in the same unit
#   change           percent, or percentage points for a percentage KPI; nil where a percent would mislead (the sign changed, or a zero base)
#   rank             among the companies reporting in the commonest unit; crores and millions of unknown currency are never ranked together
#   change_amount    the same change as an amount, in the KPI's unit ("10 stores", "0.82 crores")
#   growth_per_year  the compound yearly growth over the periods shown, when they span whole years
#   reported_name    what the company itself calls the KPI, when that is another name (Sahaay's COGS is its Interest Expense)
#   note             why a figure is missing or not ranked. A company that has not reported still gets a row, so "who has not reported" is
#                    answered by the same lookup, and nobody is dropped silently
#
# "Cash runway" is the latest cash over its average monthly fall (runway), and our_share gives only our part of each amount, by the cap table
# (PortfolioOwnership). Both were left out until their definitions were agreed (Dec 27, 2026).
#
# "Latest" has two meanings across companies, and one must be chosen (latest, Dec 27, 2026):
#   same_period    the newest period most companies have reported. Everyone is judged on the same quarter; who is behind has no figure
#   each_company   each company's own newest approved figure, whatever its date. The dates differ, so each row says its own, and a figure more
#                  than a year behind the others, or of a company we have sold, is shown and not ranked
#
# What a KPI may be made of is read by PortfolioKpiFormula ("Gross margin", "PAT % of Total Equity"); twelve-month and yearly sums are
# PortfolioKpiTotals; the total, average or median across companies is PortfolioKpiCombined.
#
# The rules follow the KPI comparison review (JarvisReviewPack::KpiComparison): approved figures only, nothing dated after today, rows the
# system cumulated from months are not reported figures, and the latest entry wins when a company has two for one period.
class PortfolioKpiComparison
  MAX_KPIS = 4
  # One company's whole KPI sheet ("every Kirana KPI against budget") is still a table a person can read
  MAX_KPIS_ONE_COMPANY = 25
  ALL_KPIS = "all"
  # Thirteen quarters: the latest and the same quarter three years earlier
  MAX_PERIODS = 13
  MAX_ROWS = 200
  # More companies than this that have never reported a KPI are folded into one line
  MAX_NEVER_NAMED = 6
  COMPARISONS = %w[previous year_ago budget investment_case].freeze
  # KpiReport tags that hold a plan rather than what happened. Firms write the investment case as "IC", "IC Case" or "Ic Case"
  PLANS = { "budget" => ["budget"], "investment_case" => ["ic", "ic case", "investment case"] }.freeze
  LATEST = %w[same_period each_company].freeze
  # Further behind the period most companies are at than this, a company's newest figure says nothing about now
  TOO_OLD = 366
  SORTS = %w[value_desc value_asc change_desc change_asc].freeze
  # KpiReport#period as stored, with the length of one period in days
  # Reports typed in long ago say "annual" or "Quarterly"
  QUARTER_FIRST = %w[quarter month].freeze
  PERIOD_WORDS = { "monthly" => "month", "quarterly" => "quarter", "half yearly" => "half year", "half-yearly" => "half year", "annual" => "year", "annually" => "year",
                   "yearly" => "year" }.freeze
  PERIOD_DAYS = { "month" => 31, "quarter" => 92, "half year" => 183, "year" => 366, "ytd" => 366 }.freeze
  # "Revenue / Orders" in crores is 0.0000409, which was shown as 0.0 (Dec 21, 2026). When the largest result in a unit is below this, the
  # figures in that unit are given in full instead: 409
  TINY_RATIO = BigDecimal("0.1")
  FULL_AMOUNT_NOTE = "A full amount, not in %<unit>s."
  # Year-to-date reports a month apart are different periods, however long each one is
  YTD_TOLERANCE = 15
  # Enough history for three years, the twelve months before the oldest of them, and the year before that to compare with
  WINDOW = 63.months

  # A quarter between two others with nothing on record. It has a row, so that a chart breaks there instead of joining across it (G54)
  GAP_NOTE = "No approved figure on record for this period: say so."

  # Runway looks back over this many periods: one bad quarter alone is a noisy rate to divide by
  RUNWAY_PERIODS = 2

  # Words the model can act on, from anywhere below
  class Refused < StandardError; end

  # KPIs whose standard name or own name is one the question uses
  NAMED = "LOWER(investor_kpi_mappings.standard_kpi_name) IN (:names) OR LOWER(kpis.name) IN (:names)"

  # One reported figure. `stored` is as the database holds it; `scale` turns it into the unit it is reported in
  # `months` is how much of the year a year-to-date sum covers.
  Point = Struct.new(:id, :company_id, :as_of, :period, :stored, :scale, :data_type, :denomination, :unit, :currency, :doubtful, :reported_in, :nature,
                     :made_of, :months, :reported_name, keyword_init: true) do
    def value = stored.to_d / scale
    # Figures are only ranked or subtracted within one of these. `reported_in` is the denomination before a tiny ratio was given in full, so
    # that a company in crores and one in millions of unknown currency stay apart. Nine months of one year are not set beside six of another's.
    # A percentage is a percentage, whatever else its mapping says
    def signature = data_type == "percentage" ? [data_type, nil, nil, nil, months] : [data_type, denomination, currency, reported_in, months]
  end

  # @param add_up [String, nil] one of PortfolioKpiTotals::MODES
  # @param annualise [Boolean] one period's figure as a yearly rate
  # @param combine [String, nil] one of PortfolioKpiCombined::MODES
  # @param our_share [Boolean] only our part of each amount: the figure times the share of the company we own
  # @param same_companies [Boolean] with combine: only the companies that have a figure in every period shown
  # @param latest [String, nil] one of LATEST; same_period when left out
  # @param skip_unknown [Boolean] leave out a KPI nobody reports instead of refusing: for callers that ask for fixed names
  def initialize(user:, kpis:, portfolio_company_ids: nil, fund_id: nil, sector: nil, period: nil, as_of: nil, periods: nil, compare_with: nil, sort: nil,
                 add_up: nil, annualise: false, combine: nil, our_share: false, same_companies: false, latest: nil, skip_unknown: false)
    @user = user
    @asked = Array(kpis).map { |name| name.to_s.squish }.compact_blank.uniq(&:downcase)
    @company_ids = Array(portfolio_company_ids).compact_blank.map(&:to_i)
    @fund_id = fund_id.presence
    @period = period_type(period.presence)
    @as_of = as_of.presence
    @periods = (periods.presence || 1).to_i.clamp(1, MAX_PERIODS)
    @compare_with = compare_with.presence
    @sort = sort.presence || "value_desc"
    @sector = sector.to_s.squish.presence
    @add_up = add_up.presence
    @asked_against = @compare_with
    @skip_unknown = skip_unknown
    @labels = {}
    @annualise = annualise == true
    @combine = combine.presence
    @our_share = our_share == true
    @same_companies = same_companies == true
    @each_latest = latest == "each_company"
  end

  def period_type(words) = words && PERIOD_WORDS.fetch(words.to_s.downcase, words.to_s.downcase)

  def said(period) = period == "ytd" ? "year to date" : period

  # The name asked for => the name on its rows ("Revenue" => "Total Revenue")
  attr_reader :labels

  # company id => why its newest figure says nothing about now, with latest each_company. For callers that draw the rows
  attr_reader :apart

  # company id => the period it reports in, for those that do not report in the one compared. For callers that want each company's own
  attr_reader :other_periods

  # @return [Array<Hash>, Hash] the rows, or { error: } in words the model can act on
  def call
    @other_periods = {}
    @apart = {}
    return { error: "Name at least one KPI, e.g. kpis: [\"Revenue\"]." } if @asked.empty?
    return { error: "Use add_up or annualise, not both." } if @add_up && @annualise
    return { error: refused_options } if refused_options

    # The KPI screen needs enable_kpis, as list_portfolio_kpis does
    return [] unless Pundit.policy(@user, Kpi).index?

    @until = @as_of ? PortfolioCompanyReading.whole_date(@as_of) : Time.zone.today
    @companies = companies
    return { error: "No such portfolio company or fund, or it is not one you can see." } if @companies.empty?

    asked = kpis_asked
    formulas = asked.map { |name| PortfolioKpiFormula.new(name, ->(given) { proper_name(given) }) }
    formulas = formulas.reject(&:unknown) if @skip_unknown
    return [] if formulas.empty?

    @labels = formulas.to_h { |formula| [formula.asked, formula.label] }
    # Every KPI the question touches is read together: one query for each kind of figure, however many KPIs were asked for
    @names = formulas.flat_map(&:every_name).map(&:downcase).uniq
    rows = formulas.flat_map { |formula| rows_for(formula) }
    # Asked for everything: a KPI with nothing to show for the period adds only noise
    rows = rows.reject { |row| row[:value].nil? && row[:note].to_s.include?("not on record") } if asked != @asked
    rows.size > MAX_ROWS ? { error: "That is #{rows.size} rows. Ask for fewer companies, KPIs or periods." } : rows
  rescue Date::Error
    { error: "as_of must be a date as YYYY-MM-DD." }
  rescue Refused => e
    { error: e.message }
  end

  private

  # Options that mean nothing together. Refused in words, so that another question is never answered instead
  def refused_options
    return "same_companies is for a total, average or median: pass combine too." if @same_companies && !@combine
    return "same_companies keeps to the companies with a figure in every period: ask for two or more periods, or pass compare_with." if @same_companies && @periods == 1 && !@compare_with
    # Each company's own dates never line up into periods to add up
    return "latest each_company gives each company one date of its own: leave periods and same_companies out, or use latest same_period." if @each_latest && @combine && (@periods > 1 || @same_companies)

    nil
  end

  # The KPIs named, or every one of a single company's
  def kpis_asked
    all = @asked.size == 1 && @asked.first.casecmp?(ALL_KPIS)
    raise Refused, "\"all\" is for one company: pass its id in portfolio_company_ids." if all && @companies.size > 1

    limit = @companies.size == 1 ? MAX_KPIS_ONE_COMPANY : MAX_KPIS
    raise Refused, "Compare at most #{limit} KPIs at once." if @asked.size > limit
    return @asked unless all

    # One name for each mapping, the firm's standard one first, so that a KPI is not listed under both its names
    found = visible_kpis.approved.actuals.unscope(:order).left_joins(:investor_kpi_mapping)
                        .distinct.pluck(Arel.sql("COALESCE(NULLIF(investor_kpi_mappings.standard_kpi_name, ''), kpis.name)"))
    found.uniq(&:downcase).sort.first(MAX_KPIS_ONE_COMPANY)
  end

  # id => name, only the companies this user may see
  def companies
    scope = Pundit.policy_scope(@user, Investor).portfolio_companies
    scope = scope.where(id: @company_ids) if @company_ids.any?
    if @fund_id
      held = Pundit.policy_scope(@user, PortfolioInvestment).where(fund_id: @fund_id).distinct.pluck(:portfolio_company_id)
      scope = scope.where(id: held)
    end
    scope = in_sector(scope) if @sector
    scope.pluck(:id, :investor_name).to_h.tap { |found| check_found(found) }
  end

  # Of three companies named, one left out in silence makes a total look like all three. None found has its own answer in `call`
  def check_found(found)
    missing = @company_ids - found.keys
    return if missing.empty? || found.empty?

    raise Refused, "No such portfolio company, or not one you can see#{' in that fund or sector' if @fund_id || @sector}: id #{missing.join(', ')}. Leave it out and ask again."
  end

  # The company's own sector, in any case. An unknown one is refused with the sectors there are, never answered with nothing
  def in_sector(scope)
    found = scope.where("LOWER(investors.sector) = ?", @sector.downcase)
    return found if found.exists?

    sectors = scope.unscope(:order).where.not(sector: [nil, ""]).distinct.pluck(:sector).sort
    raise Refused, sectors.any? ? "No portfolio company is in the sector \"#{@sector}\". The sectors are: #{sectors.join(', ')}." : "No portfolio company has a sector recorded."
  end

  # Companies whose every position is gone (sold, written off to nil units or converted). One with no position at all is not "gone"
  def no_longer_held
    @no_longer_held ||= Pundit.policy_scope(@user, AggregatePortfolioInvestment).where(portfolio_company_id: @companies.keys)
                              .group(:portfolio_company_id).maximum(:quantity).select { |_id, most| most.to_d <= 0 }.keys
  end

  # ---- Which figures ----------------------------------------------------------------------------------------------------------

  def rows_for(formula)
    @formula = formula
    raise Refused, "No KPI is called \"#{@formula.unknown}\" here. The KPIs reported are: #{known_names.first(40).join(', ')}." if @formula.unknown

    @gaps = {}
    @plans = {}
    @reported_periods = {}
    @planned_periods = {}
    @chosen_period = nil
    @tiny = []
    @nothing_below = nil
    @no_share = []
    actuals = series(:actuals)
    actuals = our_part(actuals, :actuals) if @our_share
    # Twelve months against "the period before" means the twelve months before, not the twelve that ended a quarter ago and share nine of them
    # (spoken test, Dec 21, 2026: 362.37 was set against 344.25 instead of 304.05). A year so far is the same: two quarters against one is not growth
    @compare_with = @asked_against == "previous" && (%w[last_12_months year_to_date].include?(@add_up) || @base_period == "ytd") ? "year_ago" : @asked_against
    budgets = PLANS.key?(@compare_with) ? series(@compare_with) : {}
    budgets = our_part(budgets, @compare_with) if @our_share
    @plans = budgets
    @pending = pending_dates(@formula.names)
    @days = days_between(actuals)
    # A few days either side of the period end is still the same period
    @tolerance = @base_period == "ytd" && !@add_up ? YTD_TOLERANCE : @days / 3
    # With as_of given the period asked for is that one, even when nobody reported it
    @target = @as_of ? @until : newest_common(actuals)
    (@companies.keys - actuals.keys).each do |id|
      own = (PERIOD_DAYS.keys - ["ytd"]) & @reported_periods[id].to_a
      # A quarter before a month: one month is a noisy thing to judge by
      @other_periods[id] = (own & QUARTER_FIRST).max || own.first if own.any?
    end
    build_rows(@our_share ? "Our share of #{@formula.label}" : @formula.label, actuals, budgets)
  end

  # How far apart two reports of this kind are. Year-to-date ones come monthly in one firm and quarterly in another, so that is read from them
  def days_between(actuals)
    return 366 if @add_up == "financial_year"
    return PERIOD_DAYS.fetch(@base_period.to_s, 92) unless @base_period == "ytd" && !@add_up

    apart = actuals.values.flat_map { |list| list.each_cons(2).map { |first, second| (second.as_of - first.as_of).to_i } }.sort
    PERIOD_DAYS.values.min_by { |days| (days - (apart[apart.size / 2] || 92)).abs }
  end

  # The newest period at least half as many companies have reported as the best-covered one. The first company to send its December quarter
  # must not leave everyone else with "no figure" (review, Dec 21, 2026); its newer figure is named on its row
  def newest_common(actuals)
    dates = actuals.values.flatten.map(&:as_of).uniq.sort.reverse
    return if dates.empty?

    # The last year is enough to know how many usually report
    recent = dates.select { |date| date > dates.first - 366 }
    counts = recent.index_with { |date| actuals.count { |_id, list| list.any? { |point| same_period?(point.as_of, date) } } }
    recent.find { |date| counts[date] * 2 >= counts.values.max }
  end

  # The firm's standard names and the names its companies use, for the companies being compared
  def known_names
    @known_names ||= begin
      base = visible_kpis.unscope(:order)
      (base.left_joins(:investor_kpi_mapping).distinct.pluck("investor_kpi_mappings.standard_kpi_name") + base.distinct.pluck("kpis.name")).compact_blank.uniq(&:downcase)
    end
  end

  # The firm's own spelling, whatever case the question used; nil when nobody reports it
  def proper_name(name) = known_names.find { |known| known.casecmp?(name.to_s) }

  def visible_kpis = Pundit.policy_scope(@user, Kpi).where(portfolio_company_id: @companies.keys)

  # @param tag [Symbol, String] :actuals, or the plan to set them against (PLANS)
  # @return [Hash{Integer => Array<Point>}] each company's figures, oldest first, in the one period type being compared
  def series(tag)
    points = by_formula(@formula, tag)
    points = points.select { |point| point.period == @base_period } unless @add_up || @annualise
    points.group_by(&:company_id).transform_values { |list| list.sort_by(&:as_of) }
  end

  # A company's own figure where it reports one, and ours for the rest: one company reporting "EBITDA margin" used to leave every other
  # company with none
  def by_formula(formula, tag)
    asked = @formula
    @formula = formula
    other = formula.fallback
    sides = [formula.top, formula.bottom].map { |side| side.map { |sign, name| [sign, points_for(name, tag)] } }
    # A margin somebody reports cannot be added up over a year; the one worked out from EBITDA and Revenue can. Only for a rate: taken for every
    # KPI, the eighteen companies that report "Revenue" were left out of its total, and only the three with "Net Sales" were in (Dec 21, 2026)
    return by_formula(other, tag) if other && (@add_up || @annualise) && !formula.ratio? && sides.first.flat_map(&:last).any? { |point| point.nature == :rate }

    points = divided(*sides, tag)
    return points unless other

    have = points.map(&:company_id).uniq
    rest = by_formula(other, tag).reject { |point| have.include?(point.company_id) }
    own = "As the company reports it; worked out from #{other.names.join(' and ')} for the others."
    # Copies: a figure read once is shared by every KPI worked out from it
    points = points.map { |point| point.dup.tap { |one| one.made_of ||= own } } if rest.any? && other.names.size > 1
    points + rest.map { |point| point.dup.tap { |one| one.made_of ||= other.reported_as } }
  ensure
    @formula = asked
  end

  # Our part of every amount: the figure times the share we own today, whatever the period, as nothing says what we owned at each date
  # @param series [Hash{Integer => Array<Point>}]
  def our_part(series, tag)
    raise Refused, "#{@formula.label} is not an amount of money, so our share of it means nothing. Ask for it without our_share." if series.values.flatten.any? { |point| point.data_type != "money" }

    @ownership ||= PortfolioOwnership.new(user: @user)
    series.filter_map do |id, points|
      share, round = @ownership.share_of(id)
      unless share
        # Left out and named, never guessed
        @gaps[id] = @ownership.why_not(id) if tag == :actuals
        @no_share << id if tag == :actuals
        next
      end

      made_of = "Our #{share.round(2).to_f}%#{" (fully diluted, #{round})" if round} of the company's figure."
      [id, points.map { |point| point.dup.tap { |part| part.assign(stored: point.stored * share / 100, made_of: [made_of, point.made_of].compact.join(" ")) } }]
    end.to_h
  end

  # Months of cash left: the cash at each date over its average monthly fall across the periods before it. Cash that rose is not being burnt,
  # which is said and never given as a number. New funding cannot be told from trading, so the note says that it hides the burn
  def runway(points, tag)
    points.group_by { |point| [point.company_id, point.period] }.flat_map do |(id, _period), list|
      list = list.sort_by(&:as_of)
      found = list.each_index.filter_map { |at| runway_at(list, at) }
      # Said for the newest figure only: an old quarter with a runway does not stand in for it
      @gaps[id] = no_runway(list) if tag == :actuals && found.last&.as_of != list.last.as_of
      found
    end
  end

  def runway_at(list, at)
    now = list[at]
    earlier = runway_base(list, at)
    return unless earlier && now.stored.positive? && earlier.stored > now.stored

    fall = (earlier.stored - now.stored) / months_apart(earlier, now)
    now.dup.tap do |left|
      left.assign(stored: now.stored / fall, scale: 1, data_type: "numeric", denomination: nil, unit: "months", currency: nil, reported_name: nil,
                  made_of: "Cash of #{short(now.value, now.unit)} #{now.unit}, which has fallen by #{short(fall / now.scale, now.unit)} a month on average since " \
                           "#{I18n.l(earlier.as_of)}. At that rate, not a forecast; any funding received since then hides part of the fall.")
    end
  end

  # The figure two periods back, or one when that is all there is. Not one from before a long silence
  def runway_base(list, at)
    now = list[at]
    longest = (RUNWAY_PERIODS * PERIOD_DAYS.fetch(now.period, 92)) + 15
    list[[at - RUNWAY_PERIODS, 0].max...at].find { |point| point.signature == now.signature && (now.as_of - point.as_of) <= longest }
  end

  def no_runway(list)
    now = list.last
    earlier = runway_base(list, list.size - 1)
    return "Cash is reported for one period only, so there is no rate to work a runway out from." unless earlier
    return "No cash is left: #{short(now.value, now.unit)} #{now.unit} at #{I18n.l(now.as_of)}." unless now.stored.positive?

    "Cash went from #{short(earlier.value, earlier.unit)} to #{short(now.value, now.unit)} #{now.unit} between #{I18n.l(earlier.as_of)} and #{I18n.l(now.as_of)}: it is not " \
      "falling, so there is no runway to give. Funding received in that time would hide a burn."
  end

  def months_apart(first, last) = [((last.as_of.year - first.as_of.year) * 12) + last.as_of.month - first.as_of.month, 1].max

  # The formula worked out: each side added up (and over time, when asked), then one divided by the other
  def divided(tops, bottoms, tag)
    remember_periods(tops.flat_map(&:last), tag)
    top, bottom = [tops, bottoms].map { |terms| over_time(added(terms), terms, tag) if terms.any? }
    return runway(top, tag) if @formula.runway?
    return top unless bottom
    return growth_plus_margin(top, bottom) if @formula.growth_plus_margin?
    # Both sides times four is the same margin
    raise Refused, "#{@formula.label} is already the same for a quarter or a year: ask for it without annualise." if @annualise && top.first&.made_of && bottom.first&.made_of

    in_full_when_tiny(divide(top, bottom, @formula.percent), tag)
  end

  # company id => the period types it reports in, read before anything is added up, so that "by year" is not answered with "not on record" when
  # quarters are
  def remember_periods(points, tag)
    found = points.group_by(&:company_id).transform_values { |list| list.map(&:period).uniq }
    if tag == :actuals
      choose_period(points)
      @reported_periods = (@reported_periods || {}).merge(found) { |_id, had, more| had | more }
    else
      @planned_periods = (@planned_periods || {}).merge(found) { |_id, had, more| had | more }
    end
  end

  # Chosen from the actuals and kept for the plan: the type most companies report in, unless one was asked for. Something to add up must
  # be shorter than a year
  def choose_period(points)
    shorter = points.select { |point| PortfolioKpiTotals::PER_YEAR.key?(point.period) } if @add_up || @annualise
    raise Refused, "A year-to-date or yearly figure cannot be annualised or added up: leave period out." if shorter && @period && !PortfolioKpiTotals::PER_YEAR.key?(@period)

    # The other way of working the same KPI out keeps the period already chosen
    @base_period = @period || @chosen_period || commonest_period(shorter.presence || points)
    @chosen_period ||= @base_period if points.any?
  end

  # What a company adds up from: the commonest period when it reports that, else its own (monthly beside quarterly), else its yearly figure
  def own_period(periods)
    return @base_period if @period || periods.include?(@base_period)

    (PortfolioKpiTotals::PER_YEAR.keys & periods).max_by { |period| PERIOD_DAYS[period] } || ("year" if periods.include?("year") && !@annualise)
  end

  # Revenue less COGS: every term of the same company, date and period, in the first one's unit
  def added(terms)
    (_, first), *others = terms
    return first if others.empty? && terms.first.first == 1

    indexed = others.map { |sign, points| [sign, points.index_by { |point| [point.company_id, point.as_of, point.period] }] }
    first.filter_map do |point|
      found = indexed.map { |sign, points| [sign, points[[point.company_id, point.as_of, point.period]]] }
      # A term that is not reported makes the sum unknown, not smaller
      next if found.any? { |_sign, other| other.nil? || other.data_type != point.data_type || other.currency != point.currency }

      point.dup.tap do |sum|
        sum.stored += found.sum { |sign, other| sign * other.stored }
        sum.doubtful ||= found.any? { |_sign, other| other.doubtful }
      end
    end
  end

  # One side of the formula over the stretch asked for
  def over_time(points, terms, tag)
    return points unless @add_up || @annualise

    points = points.group_by(&:company_id).flat_map do |id, list|
      own = own_period(list.map(&:period).uniq)
      next list.select { |point| point.period == own } if PortfolioKpiTotals::PER_YEAR.key?(own) || (own == "year" && @add_up)

      # Nothing shorter than a year to work with
      @gaps[id] = "Only yearly or year-to-date figures are reported: ask without #{@annualise ? 'annualise' : 'add_up'}." if tag == :actuals
      []
    end
    name = @formula.top.size == terms.size && @formula.ratio? ? @formula.label : @formula.names.join(", ")
    kinds = terms.flat_map(&:last).map(&:nature).uniq
    raise Refused, "#{name} is a rate, which cannot be added up or annualised. Ask for it period by period." if kinds.include?(:rate)
    # Four quarters of customer acquisition cost are not a year's: what cannot be told apart is not added
    raise Refused, "Nothing recorded says whether #{name} adds up over time, so it is not added. Ask for it period by period." if kinds.include?(:unknown)
    return annualised(points, kinds) if @annualise

    raise Refused, "#{name} is or uses a figure as at a date (a balance or a count), which cannot be added up. Ask for it period by period, or use annualise for a return on a balance." if kinds.include?(:balance)

    totals = PortfolioKpiTotals.new(@add_up, ->(company_id) { @fiscal_months[company_id] || (EntitySetting.geo_default_month_offset_for_fy + 1) })
    # What is missing from the plan is not why a company has no figure of its own
    totals.call(points).tap { @gaps.merge!(totals.gaps) if tag == :actuals }
  end

  # A quarter's profit times four. A balance under it (equity, assets) stays as it is
  def annualised(points, kinds)
    raise Refused, "#{@formula.label} is a figure as at a date: it has no yearly rate." if kinds.include?(:balance) && !@formula.ratio?
    return points if kinds.include?(:balance)

    points.map do |point|
      times = PortfolioKpiTotals::PER_YEAR.fetch(point.period)
      point.dup.tap { |year| year.assign(stored: point.stored * times, made_of: "One #{point.period} multiplied by #{times}: a yearly rate, not a forecast.") }
    end
  end

  # Growth in revenue on a year ago, plus EBITDA margin, in points
  def growth_plus_margin(ebitda, revenue)
    margins = divide(ebitda, revenue, true).index_by { |point| [point.company_id, point.as_of, point.period] }
    earlier = revenue.group_by { |point| [point.company_id, point.period] }
    revenue.filter_map do |point|
      margin = margins[[point.company_id, point.as_of, point.period]]
      before = earlier[[point.company_id, point.period]].find { |other| (other.as_of - (point.as_of << 12)).abs <= 15 }
      next if margin.nil? || before.nil? || !before.stored.positive? || before.signature != point.signature

      growth = (point.stored - before.stored) / before.stored
      margin.dup.tap do |sum|
        sum.assign(stored: margin.stored + growth, made_of: "Growth #{(growth * 100).round(1).to_f} plus EBITDA margin #{(margin.stored * 100).round(1).to_f}.")
      end
    end
  end

  def commonest_period(points)
    points.group_by(&:period).max_by { |period, list| [list.map(&:company_id).uniq.size, -PERIOD_DAYS.keys.index(period).to_i] }&.first
  end

  # @return [Array<Point>] one KPI's figures, from the ones read together
  def points_for(name, tag)
    @points ||= {}
    @points[[name.downcase, tag]] ||= begin
      kept = figures(tag).select { |kpi| goes_by?(name, kpi.investor_kpi_mapping&.standard_kpi_name, kpi.name) }
      # Two entries for one company and period: the later one stands
      kept.group_by { |kpi| [kpi.portfolio_company_id, kpi.kpi_report.as_of.to_date, period_type(kpi.kpi_report.period.to_s)] }
          .map { |(company_id, as_of, period), same| point(same.max_by(&:id), company_id, as_of, period) }
    end
  end

  def goes_by?(name, *given) = given.compact.any? { |own| own.casecmp?(name) }

  # The stored figures of every KPI asked for, once for the actuals and once for the plan
  def figures(tag)
    @figures ||= {}
    @figures[tag] ||= begin
      tagged = visible_kpis.approved
      tagged = tag == :actuals ? tagged.actuals : tagged.joins(:kpi_report).where("LOWER(kpi_reports.tag_list) IN (?)", PLANS.fetch(tag))
      relation = tagged.left_joins(:investor_kpi_mapping)
                       .where(kpi_reports: { as_of: (@until - WINDOW)..(@until + (@as_of ? 15.days : 0.days)) })
                       .where(NAMED, names: @names)
                       .includes(:kpi_report, :investor_kpi_mapping, :portfolio_company, :entity)
      kept = relation.reject { |kpi| kpi.value.nil? }
      months = kept.select { |kpi| period_type(kpi.kpi_report.period.to_s) == "month" }.group_by { |kpi| [kpi.portfolio_company_id, kpi.name.downcase] }
                   .transform_values { |list| list.map { |kpi| kpi.kpi_report.as_of.to_date }.uniq }
      remember_fiscal_months(kept) if @add_up || @period == "ytd"
      kept.reject { |kpi| kpi.calculated_cumulative? && !built_whole?(kpi, months) }
    end
  end

  # A quarter the system built from one or two months is not a reported figure: 110 set against 77 was two months against one. Built from
  # all three it is as good as reported. The same for a year so far, asked for by name. A year it built is worked out here from the same
  # months instead (add_up)
  def built_whole?(kpi, months)
    ends = kpi.kpi_report.as_of.to_date
    needed = case period_type(kpi.kpi_report.period.to_s)
             when "quarter" then 3
             when "ytd" then ((ends.month - @fiscal_months[kpi.portfolio_company_id]) % 12) + 1 if @period == "ytd"
             end
    return false unless needed

    months.fetch([kpi.portfolio_company_id, kpi.name.downcase], []).count { |date| date.between?((ends << needed) + 5, ends + 5) } >= needed
  end

  # company id => the month its financial year starts in
  def remember_fiscal_months(kpis)
    @fiscal_months ||= {}
    kpis.each { |kpi| @fiscal_months[kpi.portfolio_company_id] ||= KpiDateUtils.resolve_fiscal_year_start_month(kpi.portfolio_company, kpi.entity_id) }
  end

  def point(kpi, company_id, as_of, period)
    # The row list_portfolio_kpis would give: one rule for the unit, the currency and the doubtful-unit guard
    row = data_manager.send(:kpi_row, kpi)
    scale = row[:unit] == "number" ? 1 : KpiUnit.scale(kpi.investor_kpi_mapping)
    Point.new(id: kpi.id, company_id:, as_of:, period:, stored: kpi.value.to_d, scale:, data_type: row[:data_type], denomination: row[:denomination],
              unit: row[:unit], currency: row[:currency], doubtful: row[:unit_doubtful], reported_name: kpi.investor_kpi_mapping&.reported_kpi_name.presence,
              nature: PortfolioKpiTotals.nature(kpi.investor_kpi_mapping&.standard_kpi_name.presence || kpi.name, row[:category], kpi.investor_kpi_mapping&.autofill, row[:data_type]))
  end

  def data_manager = @data_manager ||= PortfolioAssistantDataManager.new(user: @user)

  # Top divided by bottom, for the same company, date and period. The stored full amounts are divided, so EBITDA in lakhs over revenue in
  # crores is still right. Money over a count stays money ("crores per store"); anything else is a plain ratio.
  def divide(tops, bottoms, percent)
    below = bottoms.index_by { |point| [point.company_id, point.as_of, point.period] }
    tops.filter_map do |top|
      bottom = below[[top.company_id, top.as_of, top.period]]
      # Before its first sale a company has no margin, which is not the same as not reporting one. Nor has it a return on equity that has gone
      # below zero: a loss over it read as a healthy +63% (Dec 21, 2026)
      without = bottom && (bottom.stored.zero? || (percent && bottom.stored.negative?))
      (@nothing_below ||= {})[top.company_id] = bottom.stored.zero? ? "nil" : "negative" if without
      next if bottom.nil? || without
      # Two amounts in different known currencies cannot be divided
      next if top.data_type == "money" && bottom.data_type == "money" && top.currency != bottom.currency

      result = top.dup
      result.stored = top.stored / bottom.stored
      result.doubtful = top.doubtful || bottom.doubtful
      result.made_of = [top.made_of, bottom.made_of].compact.first
      if percent
        result.assign(data_type: "percentage", scale: KpiUnit::PERCENT, denomination: nil, unit: "%", currency: nil)
      elsif !(top.data_type == "money" && bottom.data_type != "money")
        result.assign(data_type: "numeric", scale: 1, denomination: nil, unit: "number", currency: nil)
      end
      result
    end
  end

  # Decided on the actuals, one denomination at a time, and kept for the budgets, so both sides of a comparison are in the same unit
  def in_full_when_tiny(points, tag)
    money = points.select { |point| point.data_type == "money" && point.denomination.present? }
    @tiny |= money.group_by(&:denomination).select { |_unit, list| list.map { |point| point.value.abs }.max < TINY_RATIO }.keys if tag == :actuals
    money.each { |point| point.assign(reported_in: point.denomination, scale: 1, denomination: nil, unit: "units") if @tiny.include?(point.denomination) }
    points
  end

  # Struct has no bulk writer
  class Point
    def assign(values) = values.each { |key, value| self[key] = value }
  end

  # ---- The rows ---------------------------------------------------------------------------------------------------------------

  def build_rows(name, actuals, budgets)
    current = current_figures(actuals)
    main_unit = @main_unit = current.values.map(&:signature).tally.max_by { |signature, n| [n, signature.to_s] }&.first
    reported = current.map { |id, latest| company_rows(name, id, latest, actuals[id], budgets[id].to_a, main_unit) }
    # Over several periods, or when the companies were named ("compare Sahaay with CareFirst"), a company that is behind still has its
    # earlier figures: they are shown, unranked, with why the latest is missing. Without them its half of the chart was blank
    behind = (@periods > 1 || (@company_ids.any? && @as_of.nil?)) && @target ? (actuals.keys - current.keys).select { |id| actuals[id].last.as_of > behind_since } : []
    behind_rows = behind.flat_map do |id|
      rows = company_rows(name, id, actuals[id].last, actuals[id], budgets[id].to_a, main_unit)
      rows.last[:note] = missing_note(name, id, actuals[id], waiting?(id))
      rows
    end
    # A company behind on the latest quarter still counts in the quarters it did report
    combined = @combine ? combined_rows(name, reported.flatten + behind_rows, main_unit) : []
    rows = rank(reported, main_unit).flatten + behind_rows + combined + missing_rows(name, @companies.keys - current.keys - behind, actuals)
    # What the rows were built from is not part of the answer
    rows.each { |built| built.except!(:signature, :point, :base, :set_apart) }
    # Last of all: ranking and totals read what a row was built from, and a gap was built from nothing
    with_gaps(rows)
  end

  # The figure each company is judged by: the one for the period being compared, or its own newest
  # @return [Hash{Integer => Point}]
  def current_figures(actuals)
    return {} unless @target
    # With as_of, a company's newest figure is the newest by then
    return actuals.transform_values { |list| list.rfind { |point| point.as_of <= @target + @tolerance } }.compact if @each_latest && @as_of
    return actuals.transform_values(&:last) if @each_latest

    actuals.transform_values { |list| nearest(list, @target) }.compact
  end

  # A row for each period skipped between two figures of one company. Sums over a year are left alone: they say themselves what they lack
  def with_gaps(rows)
    # A quarter in which cash rose has no runway, though its figure is on record: it is no gap
    return rows if @periods == 1 || @add_up || @formula.runway?

    rows.each_cons(2).flat_map { |row, following| [row, *gaps_between(row, following)] } + rows.last(1)
  end

  def gaps_between(row, following)
    # Rows run company by company, oldest first; a row with no date is a company that reported nothing
    return [] unless row[:portfolio_company_id] && row[:portfolio_company_id] == following[:portfolio_company_id] && row[:as_of_date] && following[:as_of_date]

    PortfolioPeriodGaps.between(Date.iso8601(row[:as_of_date]), Date.iso8601(following[:as_of_date]), row[:period]).map do |date|
      # The unit of the figure before it, so that the gap is drawn on that figure's chart
      blank_row(row[:name], row[:portfolio_company_id]).merge(row.slice(:reported_name, :period, :data_type, :denomination, :unit, :currency),
                                                              as_of: I18n.l(date), as_of_date: date.iso8601, note: GAP_NOTE)
    end
  end

  # The total, average or median across the companies, one row for each period shown
  def combined_rows(name, rows, main_unit)
    raise Refused, "#{name} is a rate, so a total of it means nothing. Use combine average or median." if @combine == "total" && (@formula.ratio? || @formula.runway? || main_unit&.first == "percentage")

    # What is sold or a year old is no part of what the portfolio is at now
    apart, rows = rows.partition { |row| row[:set_apart] }
    combined = PortfolioKpiCombined.new(@combine, main_unit, @companies.except(*no_longer_held, *@no_share, *apart.pluck(:portfolio_company_id)),
                                        tolerance: @tolerance, waiting: @pending.to_h, any_date: @each_latest, same_companies: @same_companies, compared: @compare_with.present?)
    combined.call(rows).map do |found|
      point = found[:point]
      now = point.dup.tap { |total| total.stored = found[:value] * point.scale }
      base = point.dup.tap { |total| total.stored = found[:base] * point.scale } if found[:base]
      change, change_note = change_between(now, base)
      blank_row(name, nil).merge(
        portfolio_company: found[:label], view_link: nil, as_of: I18n.l(found[:as_of]), as_of_date: found[:as_of].iso8601, period: point.period,
        value: short(now.value, point.unit), data_type: point.data_type, denomination: point.denomination, unit: point.unit, currency: point.currency,
        compared_with: (@compare_with if base), compared_value: (short(base.value, point.unit) if base), change:, change_unit: change_unit(point, change),
        change_amount: change_amount(now, base), note: [found[:note], no_share_note, apart_note(apart), change_note, ("Not compared as a whole: not every company has the other figure." if @compare_with && base.nil?)].compact.join(" ").presence
      )
    end
  end

  # Left out of a total of our shares for a reason of its own: it has reported, and we hold no cap table
  def no_share_note = ("Left out, no usable cap table: #{@companies.values_at(*@no_share).to_sentence.delete_suffix('.')}." if @no_share.any?)

  def apart_note(apart) = ("Left out, sold or more than a year behind: #{apart.pluck(:portfolio_company).to_sentence.delete_suffix('.')}." if apart.any?)

  # How old a company's last figure may be and still stand in for the latest: the periods asked for, or for one period the one before it
  def behind_since = @target - ([@periods - 1, 1].max * @days) - @tolerance

  # The day after which a figure is within the periods asked for
  def window_start(latest) = latest - ((@periods - 1) * @days) - @tolerance

  # One company's figures for the periods asked for, oldest first
  def company_rows(name, id, latest, history, budget, main_unit)
    figures = history.select { |point| point.as_of <= latest.as_of && point.as_of > window_start(@periods > 1 && !@each_latest ? @target : latest.as_of) }
    rows = figures.map { |point| row(name, point, history, budget, main_unit) }
    # The newest approved figure is not the newest one there is: say so, or an old quarter is read out as the latest
    newer = @pending[id] if @pending[id] && @pending[id] > latest.as_of + @tolerance
    rows.last[:note] = [rows.last[:note], "A newer figure, for #{I18n.l(newer)}, is in but not approved yet."].compact.join(" ") if newer
    # Ahead of the others: its figure for the period they share is the one ranked
    ahead = history.last if @as_of.nil? && !@each_latest && history.last.as_of > latest.as_of + @tolerance
    rows.last[:note] = [rows.last[:note], "It has already reported #{I18n.l(ahead.as_of)}: pass as_of #{ahead.as_of.iso8601} for that."].compact.join(" ") if ahead
    rows.last.merge!(growth_per_year(figures))
    set_apart(rows.last, id, latest) if @each_latest
    rows
  end

  # Each company at its own date: a date unlike the others' is said on the row, and what says nothing about now is not ranked
  def set_apart(row, id, latest)
    return if same_period?(latest.as_of, @target)

    why = if no_longer_held.include?(id) then "sold"
          elsif (@target - latest.as_of).to_i > TOO_OLD then "more than a year behind"
          end
    @apart[id] = why if why
    row[:set_apart] = why.present?
    row[:note] = [row[:note], "Its own latest figure: most companies are at #{I18n.l(@target)}.", ("Not ranked: #{why}." if why)].compact.join(" ")
  end

  # Compound growth a year, from the earliest figure shown that is a whole number of years (two or more) before the latest. Nothing for a
  # percentage, or from or to a loss, where the rate has no meaning
  def growth_per_year(figures)
    last = figures.last
    return {} if last.data_type == "percentage" || last.doubtful || !last.stored.positive?

    first = figures.find { |point| whole_years(point, last) >= 2 }
    return {} unless first&.stored&.positive? && first.signature == last.signature && !first.doubtful

    years = whole_years(first, last)
    { growth_per_year: ((((last.stored / first.stored).to_f**(1.0 / years)) - 1) * 100).round(1), growth_per_year_since: first.as_of.iso8601 }
  end

  # 0 when the two dates are not whole years apart, give or take a fortnight
  def whole_years(first, last)
    years = ((last.as_of - first.as_of) / 365.25).round
    (first.as_of - (last.as_of << (12 * years))).abs <= 15 ? years : 0
  end

  # Its figure for the period being compared is in, and waiting for approval
  def waiting?(id) = @target.present? && @pending[id].present? && same_period?(@pending[id], @target)

  # Everyone without a figure for the period. Companies that report other KPIs but have never had this one ("Store Count" for a lender)
  # are one line when there are many: they are not late, it does not apply to them
  def missing_rows(name, ids, actuals)
    never = ids.select { |id| actuals[id].blank? && !waiting?(id) && @reported_periods[id].blank? }
    folded = never.size > MAX_NEVER_NAMED ? never : []
    rows = (ids - folded).map { |id| missing_row(name, id, actuals[id]) }.sort_by { |row| row[:portfolio_company] }
    return rows if folded.empty?

    rows << blank_row(name, nil).merge(portfolio_company: "#{folded.size} other companies", note: "#{name} is not on record for them.", view_link: nil)
  end

  # company id => the newest period whose figure is in but not approved yet (a Sahaay quarter, Dec 21, 2026: a list lookup quoted it as
  # final). The date is said and the figure is not: until it is approved it is not a reported figure. A ratio waits on both its KPIs
  def pending_dates(names)
    found = names.map do |name|
      rows = pending_rows.select { |_id, standard, own, _as_of| goes_by?(name, standard, own) }
      rows.group_by(&:first).transform_values { |same| same.map(&:last).max.to_date }
    end
    found.reduce { |first, second| first.slice(*second.keys) }
  end

  # [company id, standard name, own name, newest date], for every KPI asked for
  def pending_rows
    @pending_rows ||= visible_kpis.unapproved.actuals.left_joins(:investor_kpi_mapping).unscope(:order)
                                  .where(kpi_reports: { as_of: ..@until }).where(NAMED, names: @names)
                                  .group("kpis.portfolio_company_id", "investor_kpi_mappings.standard_kpi_name", "kpis.name")
                                  .maximum("kpi_reports.as_of").map { |keys, as_of| [*keys, as_of] }
  end

  def same_period?(date, target) = (date - target).abs <= @tolerance

  # The figure of the period ending on (or nearest to) a date. The first within reach was taken before: June 2026 was set against February 2025
  def nearest(points, date) = points.select { |point| same_period?(point.as_of, date) }.min_by { |point| (point.as_of - date).abs }

  # Each company's rows stay together, oldest first; the companies are ordered by their newest figure (or its change)
  def rank(groups, main_unit)
    key = @sort.start_with?("change") ? :change : :value
    comparable, others = groups.partition { |rows| rows.last[:signature] == main_unit && !rows.last[:unit_doubtful] && !rows.last[:set_apart] && rows.last[key] }
    comparable = comparable.sort_by { |rows| rows.last[key] }
    comparable.reverse! if @sort.end_with?("desc")
    comparable.each.with_index(1) { |rows, place| rows.last[:rank] = place }
    others.each { |rows| rows.last[:note] ||= rows.last[:signature] == main_unit ? "Not ranked: no change can be worked out." : not_ranked(rows.last) }
    comparable + others
  end

  # What sets it apart: "in another unit or currency" was read out as "a different currency" when none was recorded (Dec 21, 2026)
  def not_ranked(row)
    return if row[:unit_doubtful]
    return "Not ranked: it covers #{row[:point].months} months of its financial year, and the others do not." if row[:point].months && row[:signature][0..-2] == @main_unit.to_a[0..-2]

    unit = row[:unit] == "number" ? "a plain number" : [row[:currency], row[:unit]].compact.join(" ")
    "Not ranked: reported in #{unit}#{', with no currency recorded' if row[:data_type] == 'money' && row[:currency].blank?}, unlike the others."
  end

  def row(name, point, history, budget, main_unit)
    base, base_note = usable(*base_for(point, history, budget))
    change, change_note = change_between(point, base)
    blank_row(name, point.company_id).merge(
      reported_name: own_name(point), as_of: I18n.l(point.as_of), as_of_date: point.as_of.iso8601, period: point.period, value: short(point.value, point.unit), data_type: point.data_type,
      denomination: point.denomination, unit: point.unit, currency: point.currency, compared_with: (@compare_with if base),
      compared_as_of: (I18n.l(base.as_of) if base), compared_as_of_date: base&.as_of&.iso8601, compared_value: (short(base.value, base.unit) if base), change:,
      change_unit: change_unit(point, change), change_amount: change_amount(point, base), change_per_month: change_per_month(point, base), unit_doubtful: point.doubtful,
      note: [("No longer held." if no_longer_held.include?(point.company_id)), point.made_of, base_note, change_note,
             (format(FULL_AMOUNT_NOTE, unit: point.reported_in) if point.reported_in), ("Its recorded unit looks wrong: do not quote it." if point.doubtful)].compact.join(" ").presence,
      signature: point.signature || main_unit, point:, base:
    )
  end

  # The company's own word for one KPI. A margin or a ratio is ours, and has none
  def own_name(point) = (point.reported_name unless @formula.ratio? || @formula.names.many? || point.reported_name.to_s.casecmp?(@formula.label))

  def change_unit(point, change)
    return unless change

    point.data_type == "percentage" ? "percentage points" : "percent"
  end

  # "Ten stores", "0.82 crores": the change in the KPI's own unit. Given across a change of sign too, where a percent would mislead. For a
  # percentage KPI `change` already is the points
  def change_amount(point, base)
    return if base.nil? || point.data_type == "percentage" || base.signature != point.signature

    short(point.value - base.value, point.unit)
  end

  # A balance that fell by 0.82 in a quarter fell by 0.27 a month: the nearest thing to a burn rate the figures can give
  def change_per_month(point, base)
    return unless @compare_with == "previous" && point.nature == :balance && base && point.data_type == "money" && !@formula.ratio?

    months = ((point.as_of.year - base.as_of.year) * 12) + point.as_of.month - base.as_of.month
    short((point.value - base.value) / months, point.unit) if months > 1 && base.signature == point.signature
  end

  # Every row has every key: the table's columns are read from the first row
  def blank_row(name, company_id)
    { rank: nil, portfolio_company: @companies[company_id], portfolio_company_id: company_id, name:, reported_name: nil, as_of: nil, as_of_date: nil, period: nil, value: nil,
      data_type: nil, denomination: nil, unit: nil, currency: nil, compared_with: nil, compared_as_of: nil, compared_as_of_date: nil, compared_value: nil, change: nil,
      change_unit: nil, change_amount: nil, change_per_month: nil, growth_per_year: nil, growth_per_year_since: nil, unit_doubtful: false, note: nil, view_link: ("/investors/#{company_id}" if company_id) }
  end

  # A budget typed in rupees under a KPI in crores made CareFirst 99.9% short of it. What looks wrong is not compared with, and that is said
  def usable(base, note)
    return [base, note] unless base&.doubtful

    [nil, "Not compared: the #{@compare_with == 'previous' ? 'earlier figure' : @compare_with.humanize.downcase}'s recorded unit looks wrong."]
  end

  # @return [Array(Point, String)] what the figure is set against, and why there is nothing when there is not
  def base_for(point, history, budget)
    case @compare_with
    when *PLANS.keys
      found = nearest(budget, point.as_of)
      [found, (no_plan(point.company_id) unless found)]
    when "year_ago"
      found = nearest(history, point.as_of << 12)
      [found, ("No figure a year earlier." unless found)]
    when "previous"
      found = history.rfind { |candidate| candidate.as_of < point.as_of }
      # Urban Loom skipped a quarter: its "previous" figure is two quarters old, and that must be said
      gap = found && (point.as_of - found.as_of) > @days + @tolerance
      [found, found ? ("The period before was not reported; compared with #{I18n.l(found.as_of)}." if gap) : "No earlier figure."]
    else [nil, nil]
    end
  end

  # A yearly budget is not "no budget" to somebody asking about a quarter
  def no_plan(company_id)
    plan = @compare_with.humanize.downcase
    others = (@planned_periods || {})[company_id].to_a - [@base_period]
    return "No #{plan} for this period." if others.empty? || @add_up

    "Its #{plan} is by #{others.map { |period| said(period) }.to_sentence}, not by #{said(@base_period)}#{': use add_up financial_year' if others.include?('year')}."
  end

  # Percent for amounts and counts, points for a percentage. Nothing across a change of sign or from zero, where a percent would mislead
  def change_between(point, base)
    return [nil, nil] unless base
    return [nil, "The two figures are in different units."] unless base.signature == point.signature
    return [(point.value - base.value).round(1).to_f, nil] if point.data_type == "percentage"
    return [nil, "No percent: the earlier figure is zero."] if base.value.zero?
    return [nil, point.value.negative? ? "Turned from a positive to a negative figure." : "Turned from a negative to a positive figure."] if (point.value * base.value).negative?

    [((point.value - base.value) / base.value.abs * 100).round(1).to_f, nil]
  end

  # A company with nothing for the period: when it last reported, and what
  def missing_row(name, id, history) = blank_row(name, id).merge(note: missing_note(name, id, history, waiting?(id)))

  def missing_note(name, id, history, waiting)
    last = history.to_a.last
    gone = "No longer held. " if no_longer_held.include?(id)
    # Without a cap table there is no share of it, approved or not
    last_words = if @gaps[id] && (!waiting || @no_share.include?(id))
                   @gaps[id]
                 elsif last
                   figure = last.doubtful ? "" : " (#{short(last.value, last.unit)} #{last.unit unless last.unit == 'number'})".squeeze(" ").sub(" )", ")")
                   "Last reported #{I18n.l(last.as_of)}#{figure}#{against_plan(id, last)}."
                 elsif @nothing_below&.key?(id)
                   "#{name} cannot be worked out while #{@formula.bottom.map(&:last).to_sentence} is #{@nothing_below[id]}."
                 elsif @reported_periods[id].to_a.include?(@base_period)
                   "It reports some of what #{name} needs, but not all of it for one period."
                 elsif @reported_periods[id].present?
                   "#{name} is reported by #{@reported_periods[id].map { |period| said(period) }.to_sentence} here, not by #{said(@base_period)}: ask for that period, or for add_up #{@base_period == 'ytd' ? 'year_to_date' : 'financial_year'}."
                 else
                   "#{name} is not on record for this company."
                 end
    asked_for = if waiting then "The figure for #{I18n.l(@target)} is in but not approved yet. "
                elsif @target then "No figure for #{I18n.l(@target)}. "
                end
    "#{gone}#{asked_for}#{last_words}"
  end

  # Sahaay's September is not approved, and its June missed the budget: asked who missed, June is the answer there is
  def against_plan(id, last)
    plan = nearest(@plans[id].to_a, last.as_of)
    change, = change_between(last, plan) unless last.doubtful || plan&.doubtful
    return unless change

    ", #{change.abs}#{last.data_type == 'percentage' ? ' points' : '%'} #{change.negative? ? 'below' : 'above'} its #{@compare_with.humanize.downcase} of #{short(plan.value, plan.unit)}"
  end

  # 96.6276277 is given as 96.63. Below 1 four decimals are kept, so that 0.4714 crores per store does not read as 0.47; a percentage
  # always has two
  def short(value, unit) = value.round(value.abs < 1 && unit != "%" ? 4 : 2).to_f
end
