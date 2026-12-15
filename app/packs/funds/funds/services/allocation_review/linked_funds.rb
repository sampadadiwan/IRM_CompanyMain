module AllocationReview
  # Why a feeder fund's figure differs from the same figure added up over its folios in the master fund, for one
  # period. The difference is followed down the feeder's rule: every input that differs is shown with whether it
  # raises or lowers the figure, as two differences may hide each other, and then the portfolio companies behind it.
  #
  # Example: a feeder's realized gain is 20.5 crore above its folios in the master. Sales it records for its own
  # units in the master fund, at no cost, add 22 crore; its own expenses, charged to the companies sold, take off 1.5.
  class LinkedFunds
    MAX_DEPTH = 4
    MAX_INPUTS = 4
    MAX_COMPANIES = 5
    MAX_RECORDS = 5
    # An input whose difference is less than this share of the first difference is left out
    MATTERS = BigDecimal("0.01")

    # @param user [User] records are read through their own access
    # @param feeder_run [AllocationRun] the feeder's run
    # @param master_run [AllocationRun] the master's run of the period that ends on the same day
    def initialize(user, feeder_run, master_run, name:)
      @user = user
      @feeder = RunFacts.new(feeder_run)
      @master = RunFacts.new(master_run)
      @asked = name.to_s.strip
      @folios = feeder_run.fund.commitments_in_master.order(:folio_id).pluck(:id, :folio_id).to_h
      @window = LinkedWindow.new(@feeder, @master, @folios.keys)
    end

    def call
      return { message: "This fund has no folio in its master fund" } if @folios.empty?

      name = @window.spelled(@asked)
      return { message: "Neither fund has a figure with exactly that name in this period", which_figure: @feeder.similar_names(@asked) } unless name

      @name = name
      @total = @window.moved(name, :change)
      { figure: name, as_at: @feeder.date(@feeder.run.end_date), master_fund: fund(@master).merge(folios: @folios.values, total: shown(name, both(name)[0])),
        feeder_fund: fund(@feeder).merge(total: shown(name, both(name)[1])), difference: shown(name, @total), **verdict }.compact
    end

    private

    def verdict
      return { agree: "The two figures are the same" } if @total.abs < @feeder.rounding(@name)

      { feeder_is: @total.positive? ? "higher" : "lower", periods_differ: periods_differ, portfolio_companies: companies(@name, :change),
        made_of: made_of(@name, :change, MAX_DEPTH, [@name], 1) }.compact
    end

    # A total to date compares whatever day the periods began; a figure of the period alone does not
    def periods_differ
      return nil if @feeder.run.start_date == @master.run.start_date

      "The two runs began on different days. A total to date can be compared; a figure for the period alone cannot"
    end

    def fund(facts) = { fund: facts.fund.name, fund_id: facts.fund.id, view_link: "/funds/#{facts.fund.id}", period: "#{facts.date(facts.run.start_date)} – #{facts.date(facts.run.end_date)}" }
    def both(name, measure = :change) = @window.both(name, measure)
    def shown(name, cents) = cents.nil? ? "no entry" : @feeder.amount(name, cents)

    # ── Down the rule ────────────────────────────────────────────────────────

    # @param direction [Integer, nil] 1 when a rise of this figure raises the one asked about, -1 when it lowers it,
    #   nil when that cannot be told
    def made_of(name, measure, depth, seen, direction)
      return nil if depth.zero?

      inputs = reader.call(name, measure:).reject { |input| seen.include?(input.name) || input.cents.abs < @total.abs * MATTERS }.first(MAX_INPUTS)
      signs = signs(inputs, @window.moved(name, measure), name)
      inputs.map do |input|
        in_master, in_feeder = both(input.name, input.measure)
        sign = signs && direction && (signs[input.name] * direction)
        { figure: input.name, master_fund: shown(input.name, in_master), feeder_fund: shown(input.name, in_feeder), difference: shown(input.name, input.cents),
          effect: sign && effect(input, sign), view_link: formula_link(input.name),
          portfolio_companies: companies(input.name, input.measure), made_of: made_of(input.name, input.measure, depth - 1, seen + [input.name], sign) }.compact
      end.presence
    end

    def reader = @reader ||= MoveInputs.new(@feeder, @window)
    def formula_link(name) = @feeder.formula_for(name)&.then { |formula| "/fund_formulas/#{formula.id}" }

    # { input => 1 or -1 } when there is exactly one way of adding and taking away the inputs' differences that gives
    # the figure's own: that is how the rule combines them. Nil when they do not add up, or do so in two ways.
    def signs(inputs, difference, name)
      return nil if inputs.empty?

      ways = [1, -1].repeated_permutation(inputs.size).select { |way| (way.zip(inputs).sum { |sign, input| sign * input.cents } - difference).abs < @feeder.rounding(name) * inputs.size }
      ways.one? ? inputs.map(&:name).zip(ways.first).to_h : nil
    end

    def effect(input, sign)
      change = input.cents * sign
      "#{change.positive? ? 'raises' : 'lowers'} the feeder's #{@name} by #{shown(input.name, change.abs)}"
    end

    # ── Portfolio companies ──────────────────────────────────────────────────

    def companies(name, measure)
      rows = @window.by_company(name, measure).map { |id, (in_master, in_feeder)| [id, in_master, in_feeder, in_feeder.to_d - in_master.to_d] }
                    .select { |row| row.last.abs >= @feeder.subunit }.sort_by { |row| -row.last.abs }
      return nil if rows.empty?

      names = Investor.where(id: rows.first(MAX_COMPANIES).map(&:first)).index_by(&:id)
      listed = rows.first(MAX_COMPANIES).map do |id, in_master, in_feeder, difference|
        only_here = in_master.to_d.zero? && in_feeder.to_d.nonzero?
        { company: names[id]&.investor_name, view_link: "/investors/#{id}", master_fund: shown(name, in_master), feeder_fund: shown(name, in_feeder), difference: shown(name, difference),
          only_in: ("the feeder fund" if only_here) || ("the master fund" if in_feeder.to_d.zero?), transactions: (transactions(id) if only_here) }.compact
      end
      rest = rows.drop(MAX_COMPANIES)
      rest.any? ? listed << { others: rest.size, difference: shown(name, rest.sum(&:last)) } : listed
    end

    # What was bought and sold of a company only the feeder has, once for each company
    def transactions(company_id)
      @told ||= Set.new
      return nil unless @told.add?(company_id)

      Pundit.policy_scope(@user, PortfolioInvestment).where(fund_id: @feeder.fund.id, portfolio_company_id: company_id, investment_date: ..@feeder.run.end_date)
            .reorder(Arel.sql("ABS(portfolio_investments.amount_cents) DESC")).limit(MAX_RECORDS).map do |investment|
        { kind: investment.quantity.to_d.negative? ? "Sale" : "Purchase", date: @feeder.date(investment.investment_date), amount: @feeder.money(investment.amount_cents),
          cost_of_what_was_sold: (@feeder.money(investment.cost_of_sold_cents) if investment.quantity.to_d.negative?), entered_on: @feeder.date(investment.created_at), view_link: "/portfolio_investments/#{investment.id}" }.compact
      end.presence
    end
  end
end
