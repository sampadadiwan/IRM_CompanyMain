class DemoEntity
  # The cap table of every portfolio company the equity funds bought: who owns it, round by round.
  #
  # What is INPUT and what is WORKED OUT:
  #   from the funds' own records — the firm's shares, dates and prices, so its row always equals what the funds hold
  #   from the company's story    — the total number of shares, the one its valuations are worked out on, and when it raised money
  #   made up                     — the other holders: two founders, an option pool, angels and co-investors, who hold the rest
  #   app                         — every percentage, total and chart
  #
  # Example, Kirana after its 1:5 split: founders, angels and the pool start it; Fund I comes in at the Series A, follows on at the Series B, and
  # Fund II buys in the follow-on round. The firm's row is the two funds' shares added up.
  #
  # Two ways of keeping a cap table, as in the app: a company the firm still holds in full has investment rows, which add up. One it has sold
  # (part of) has a full snapshot per round instead (shareholder positions), because shares can only be added to investment rows, never taken away.
  # The app keeps a company to one of the two.
  class CapTableDesk
    # Who holds the shares before the first round the firm joins, as a part of them. The founders have what is left over
    ANGELS = 0.07
    OPTION_POOL = 0.08
    LEAD = 0.12
    # What the early holders paid, as a part of the first price the firm paid
    FOUNDER_PRICE = 0.01
    ANGEL_PRICE = 0.25
    # A company without a share count of its own: the firm's first purchase is this part of it
    USUAL_STAKE = 0.1
    # A purchase this soon after the company raised money belongs to that round
    SAME_ROUND = 90.days

    ANGEL_INVESTOR = "Angel Syndicate".freeze
    LEAD_INVESTOR = "Cedarline Ventures".freeze
    GROWTH_INVESTOR = "Quillmark Growth Partners".freeze
    SHARE_BUYER = "Fernhollow Strategic Holdings".freeze
    POOL = "ESOP Pool".freeze
    OPTIONS = "ESOP Options".freeze

    # One holder's shares in one round; a sale has a minus. price_cents is per share
    Line = Struct.new(:holder, :category, :subgroup, :instrument, :shares, :price_cents, keyword_init: true) do
      def key = [holder, instrument]
      def options? = instrument == OPTIONS
    end
    Round = Struct.new(:name, :date, :lines, keyword_init: true)

    # funds: the equity funds (a borrower of the debt fund has a lender, not a shareholder). stories: portfolio company's Investor id => PortfolioCompany,
    # for the companies that have one
    def initialize(entity:, funds:, stories:, say:)
      @entity = entity
      @funds = funds
      @stories = stories
      @say = say
    end

    def run
      companies.each { |company| write(company, rounds(company)) }
      @say.call("  Cap tables for #{companies.size} portfolio companies")
      self
    end

    # [what, ok?], read back the way the cap table screen and the assistants read it
    def checks
      tables = companies.index_with { |company| CapTableReading.new(company:, group_by: "category").call }
      own = tables.transform_values { |rows| rows.find { |row| row[:is_self] } }
      [["every portfolio company has a cap table", tables.any? && tables.values.all?(&:present?)],
       ["the firm's shares are what its funds hold", own.all? { |company, row| row && (row[:fully_diluted] - held(company)).abs < 1 }],
       ["each cap table adds up to the shares the company has issued", tables.all? { |company, rows| rows.present? && (rows.last[:fully_diluted] - issued(company)).abs < 1 }]]
    end

    private

    def companies = @companies ||= @entity.investors.where(id: trades.keys).order(:id).to_a

    # Every purchase and sale of shares, by company. A note that became shares is left out: the shares it became have a row of their own
    # Asked of the instrument: the app leaves the category of converted shares blank
    def trades
      @trades ||= PortfolioInvestment.where(fund: @funds, transfer_quantity: [nil, 0], investment_instrument: InvestmentInstrument.where(category: "Unlisted"))
                                     .includes(:investment_instrument)
                                     .sort_by { |trade| [day(trade), trade.id] }.group_by(&:portfolio_company_id)
    end

    def day(trade) = trade.conversion_date || trade.investment_date
    # The app's own total for each holding, not #trades: a purchase the tables missed must show up in the checks
    def held(company) = AggregatePortfolioInvestment.where(fund: @funds, portfolio_company: company).sum(:quantity)
    def purchases(company) = trades.fetch(company.id).select { |trade| trade.quantity.positive? }
    def sales(company) = trades.fetch(company.id).select { |trade| trade.quantity.negative? }
    # In the currency the shares are priced in, not the fund's
    def price_cents(trade) = trade.ex_expenses_base_amount_cents.abs / trade.quantity.abs

    # ---------- How many shares there are ----------

    # A split changed the funds' records, but not the story's share count
    def split(company) = StockAdjustment.where(portfolio_company: company).pluck(:adjustment).inject(1, :*)

    def shares_before_raise(company)
      story = @stories[company.id]
      story ? story.profile[:shares] * split(company) : (purchases(company).first.quantity / USUAL_STAKE).round
    end

    def issued(company)
      story = @stories[company.id]
      story ? story.valuations.last[:shares] * split(company) : shares_before_raise(company)
    end

    # When the company raised money by issuing new shares, if it did
    def raised_on(company)
      story = @stories[company.id]
      story.quarters[story.profile[:raise].first][:as_of] if story&.profile&.dig(:raise)
    end

    # ---------- The rounds ----------

    def rounds(company)
      first, *later = purchases(company)
      # The new shares of a raise, less what the firm itself buys afterwards, go to a co-investor
      new_shares = issued(company) - shares_before_raise(company)
      left = new_shares - later.sum(&:quantity)
      raise_date = raised_on(company)
      # A raise before the firm came in is part of the round it came in with
      growth = raise_date && raise_date > day(first)
      joined = growth ? later.select { |trade| day(trade).between?(raise_date, raise_date + SAME_ROUND) } : []

      list = [*early_rounds(company, first), series_a(company, first, lead_extra: growth ? 0 : left)]
      list << series_b(company, joined, raise_date, left) if growth
      list += (later - joined).map.with_index { |trade, i| Round.new(name: later_name(trade, i), date: day(trade), lines: [own(trade)]) }
      list += sales(company).map.with_index { |sale, i| secondary(sale, i) }
      checked(company, list.sort_by(&:date))
    end

    # The founders, then the angels, before anybody in this firm had heard of the company
    def early_rounds(company, first)
      before = shares_before_raise(company)
      angels = (before * ANGELS).round
      founders = before - angels - (before * OPTION_POOL).round - (before * LEAD).round - first.quantity
      # The same people who sign the company's board papers (PortcoDemo::Company#board)
      names = PortcoDemo::BOARD_POOL.sample(3, random: Random.new(Zlib.crc32("#{company.investor_name}-board"))).first(2)
      split = (founders * 0.6).round
      price = price_cents(first)
      [Round.new(name: "Founding", date: day(first) - 4.years,
                 lines: names.zip([split, founders - split]).map { |name, shares| line(name, "Founder", nil, shares, price * FOUNDER_PRICE) }),
       Round.new(name: "Seed", date: day(first) - 2.years, lines: [line(ANGEL_INVESTOR, "Other", "Angel", angels, price * ANGEL_PRICE)])]
    end

    # The firm's first purchase, next to the lead investor. The option pool is set up in the same round, as lead investors ask for one
    def series_a(company, first, lead_extra:)
      before = shares_before_raise(company)
      Round.new(name: "Series A", date: day(first),
                lines: [own(first), line(LEAD_INVESTOR, "Other", "Institutional", (before * LEAD).round + lead_extra, price_cents(first)),
                        # Nothing is paid for an option until it is used
                        line(POOL, "Employee", nil, (before * OPTION_POOL).round, 0, instrument: OPTIONS)])
    end

    def series_b(company, joined, raise_date, shares)
      date = joined.map { |trade| day(trade) }.min || raise_date
      Round.new(name: "Series B", date:, lines: [*joined.map { |trade| own(trade) }, line(GROWTH_INVESTOR, "Other", "Institutional", shares, price_on(company, date))])
    end

    def later_name(trade, index)
      base = trade.conversion_date ? "Bridge Conversion" : "Follow-on"
      index.zero? ? base : "#{base} #{index + 1}"
    end

    # The firm's shares go to another investor; the company issues nothing
    def secondary(sale, index)
      Round.new(name: index.zero? ? "Secondary Sale" : "Secondary Sale #{index + 1}", date: day(sale),
                lines: [own(sale), line(SHARE_BUYER, "Other", "Strategic", -sale.quantity, price_cents(sale))])
    end

    def own(trade) = line(@entity.name, "Self", nil, trade.quantity, price_cents(trade))
    def line(holder, category, subgroup, shares, price_cents, instrument: "Equity") = Line.new(holder:, category:, subgroup:, instrument:, shares:, price_cents: price_cents.round)

    # The company's last known price, the split already in it
    def price_on(company, date)
      valuations = Valuation.where(owner: company, investment_instrument: purchases(company).first.investment_instrument)
      (valuations.where(valuation_date: ..date).order(:valuation_date).last || valuations.order(:valuation_date).first).per_share_value_cents
    end

    # The made-up holders have what the firm leaves them: a changed story could leave them less than nothing
    def checked(company, list)
      short = list.flat_map(&:lines).find { |line| line.category != "Self" && !line.shares.positive? }
      raise "Cap table of #{company.investor_name}: no shares left for #{short.holder}" if short

      list
    end

    # ---------- Into the app ----------

    def write(company, list)
      sales(company).any? ? write_snapshots(company, list) : write_investments(company, list)
    end

    def write_investments(company, list)
      currency = purchases(company).first.investment_instrument.currency
      list.each do |round|
        round.lines.each do |line|
          # An option is a convertible: it counts in the fully diluted column only, until it is used
          Investment.create!(entity: @entity, portfolio_company: company, category: line.category, subgroup: line.subgroup, investor_name: line.holder,
                             investment_type: line.options? ? "Convertible" : "Equity", instrument_name: (line.instrument if line.options?),
                             funding_round: round.name, investment_date: round.date, quantity: line.shares, price_cents: line.price_cents, currency:, notes: NOTE)
        end
      end
    end

    # Each round restates everybody. A holder who sold everything stays with 0, which is how the app knows they have left
    def write_snapshots(company, list)
      holdings = {}
      list.each do |round|
        round.lines.each do |line|
          held = holdings[line.key]
          holdings[line.key] = held ? held.dup.tap { |sum| sum.shares += line.shares } : line
        end
        total = holdings.values.sum(&:shares)
        holdings.each_value do |line|
          # The holders are not stakeholders of the firm: like the upload, the row hangs on the company and carries the holder's name
          ShareholderPosition.create!(entity: @entity, investor: company, portfolio_company: company, investor_label: line.holder, category: line.category,
                                      subgroup: line.subgroup, instrument: line.instrument, position_type: "Shareholder", round_name: round.name,
                                      position_amount: line.shares, quantity_actual: line.options? ? 0 : line.shares,
                                      fully_diluted_percentage: (line.shares.to_d / total * 100).round(4))
        end
      end
    end
  end
end
