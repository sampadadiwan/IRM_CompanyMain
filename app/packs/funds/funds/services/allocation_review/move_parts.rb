module AllocationReview
  # For a figure kept for each investment: which portfolio companies moved it, and how their valuations changed.
  class MoveParts
    MAX_ROWS = 5

    # @param running [Boolean] the running totals of the name, not the period's figures
    def initialize(user, facts, name, window, running: false)
      @running = running
      @user = user
      @facts = facts
      @name = name
      @window = window
    end

    # @return [Array<Hash>, nil] the companies that moved it most; nil when the figure is not kept for each
    def call
      moves.first(MAX_ROWS).map do |id, was, now|
        { company: companies[id]&.investor_name, view_link: "/investors/#{id}", before: was ? @facts.money(was) : "no entry", after: now ? @facts.money(now) : "no entry",
          change: @facts.money(now.to_d - was.to_d), valuations: valuations(id).presence }.compact
      end.presence
    end

    private

    # [[company id, before, after]], the largest move first
    def moves
      @moves ||= begin
        was = by_company(@window.before)
        now = by_company(@window.after)
        (was.keys | now.keys).map { |id| [id, was[id], now[id]] }.reject { |_, before, after| (after.to_d - before.to_d).abs < @facts.subunit }
                             .sort_by { |_, before, after| -(after.to_d - before.to_d).abs }
      end
    end

    def by_company(dates) = @facts.amounts_by_company(dates, @name, running: @running)
    def companies = @companies ||= Investor.where(id: moves.first(MAX_ROWS).map(&:first)).index_by(&:id)

    # The last price of each instrument on either day, where it differs
    def valuations(company_id)
      was, now = [@window.before.last, @window.after.last].map { |day| last_prices(company_id, day) }
      (was.keys | now.keys).filter_map do |instrument|
        before = was[instrument]
        after = now[instrument]
        next if before && after && before.id == after.id

        { before: price(before), after: price(after) }.compact
      end.first(2)
    end

    def last_prices(company_id, day)
      Pundit.policy_scope(@user, Valuation).where(owner_type: "Investor", owner_id: company_id, valuation_date: ..day)
            .reorder(valuation_date: :desc, id: :desc).limit(50).to_a.uniq(&:investment_instrument_id).index_by(&:investment_instrument_id)
    end

    def price(valuation)
      valuation && { value_per_share: valuation.per_share_value.format, dated: @facts.date(valuation.valuation_date), entered_on: @facts.date(valuation.created_at), view_link: "/valuations/#{valuation.id}" }
    end
  end
end
