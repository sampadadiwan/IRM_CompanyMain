class DemoEntity
  # Adds the cap tables of two companies to a demo firm that is already there: irm:seed_demo_entity ONLY=cap_tables ENTITY_ID=…
  #
  # Why: "what percentage of Kirana do we own?" had one right answer in a demo firm, "no cap table is recorded". Two companies have one now: Kirana
  # with three rounds and two of our funds, CareFirst with a note that converted. The others keep none on purpose: "how much of Tandoor do we own?"
  # must still be answered with "not recorded".
  #
  # Our own lines are the purchases the funds hold: same units, day and price, checked against them before anything is made. Units are after
  # Kirana's 1:5 split, as the funds' are. The other holders and what they paid are made up; the totals come to the shares outstanding that the
  # recorded company valuations rest on.
  #
  # Neem Tree sold 600,000 of its shares to Fund II. As firms enter it, its first line stays as it was and the sale is a line of its own with a minus,
  # so that the table after Series A still shows what it held then.
  #
  # Only cap table lines (Investment) are made. No purchase, valuation, fund figure or notice is touched. Safe to run twice: a line that is there is
  # left alone. Only for a sandboxed test firm, never production or its copy.
  class CapTables < DemoEntity
    FUND_ONE = "Fund I".freeze
    FUND_TWO = "Fund II".freeze
    # Round, day, holder, category, units, price
    TABLES = {
      "Kirana Fresh Retail Pvt Ltd" => [
        ["Founding", "2018-06-01", "Nikhil Bhandari", "Founder", 21_600_000, "2"], ["Founding", "2018-06-01", "Sonal Bhandari", "Founder", 14_400_000, "2"],
        ["Founding", "2018-06-01", "ESOP pool", "Employee", 4_000_000, "2"], ["Seed", "2021-08-16", "Neem Tree Seed Fund", "Other", 8_000_000, "12.50"],
        ["Series A", "2024-02-09", FUND_ONE, "Self", 4_800_000, "56.422"], ["Series A", "2024-02-09", "Cedar Hill Growth Fund", "Other", 5_200_000, "56.422"],
        ["Series B", "2025-04-30", FUND_ONE, "Self", 750_000, "98.28"], ["Series B", "2025-04-30", "Palm Grove Capital", "Other", 8_185_000, "98.28"],
        ["Secondary", "2026-05-20", "Neem Tree Seed Fund", "Other", -600_000, "129.73992"], ["Secondary", "2026-05-20", FUND_TWO, "Self", 600_000, "129.73992"]
      ],
      "CareFirst Clinics Pvt Ltd" => [
        ["Founding", "2019-04-01", "Dr Asha Menon", "Founder", 6_900_000, "10"], ["Founding", "2019-04-01", "ESOP pool", "Employee", 575_000, "10"],
        ["Seed", "2022-07-15", "Saras Health Fund", "Other", 3_211_433, "62.50"], ["Series A", "2025-04-25", FUND_ONE, "Self", 700_000, "226.61"],
        ["Bridge conversion", "2026-09-03", FUND_ONE, "Self", 113_567, "264.16124402"]
      ]
    }.freeze
    # Shares outstanding once every line is in
    TOTALS = { "Kirana Fresh Retail Pvt Ltd" => 66_935_000, "CareFirst Clinics Pvt Ltd" => 11_500_000 }.freeze

    def initialize(entity:, execute: false, out: $stdout)
      super(name: entity.name, currency: entity.currency, execute:, out:)
      @entity = entity
    end

    # Dry run unless execute
    def run
      self.class.refuse_unless_safe!
      say("#{@execute ? 'EXECUTE' : 'DRY RUN'}: cap tables for #{@entity.name}, entity #{@entity.id}")
      problems = refusals
      raise "Nothing was created. #{problems.join('. ')}" if problems.any?

      print_lines
      return say("DRY RUN — nothing created. Set EXECUTE=1 to add them.") unless @execute

      # All or nothing, with mail off
      quietly { ActiveRecord::Base.transaction { TABLES.each { |name, lines| lines.each { |line| add(table_companies.fetch(name), *line) } } } }
      table_companies.each { |name, company| say("  #{name}: #{Investment.where(portfolio_company_id: company.id).sum(:quantity).to_i} shares. See /investors/#{company.id}") }
    end

    private

    # In-app notices, if any, never leave for a phone
    def queue_adapter = DebtFundOnly::SilentAdapter.new(->(_) {})

    # Whatever would make this unsafe, half done or untrue, before the first line
    def refusals
      setting = @entity.entity_setting
      missing = TABLES.keys - table_companies.keys
      return ["Company not found: #{missing.join(', ')}"] if missing.any?

      [("#{@entity.name} is not a sandboxed test firm" unless setting&.sandbox && setting.test_account),
       *TOTALS.map { |name, total| "The lines of #{name} do not add up to #{total}" unless TABLES[name].sum { |line| line[4] } == total },
       *TABLES.keys.map { |name| "Our lines of #{name} are not what the funds hold" unless ours(name) == held(table_companies[name]) },
       *table_companies.map { |name, company| "#{name} has a cap table of its own already" if other_lines?(name, company) }].compact
    end

    # Not `companies`: the parent keeps the firm it builds in @companies
    def table_companies = @table_companies ||= @entity.investors.portfolio_companies.where(investor_name: TABLES.keys).index_by(&:investor_name)

    def holder(name) = [FUND_ONE, FUND_TWO].include?(name) ? "#{@entity.name} #{name}" : name

    # Our lines, and the funds' own records, as [fund, day, units]
    def ours(name) = TABLES[name].select { |line| line[3] == "Self" }.map { |_round, day, fund, _category, units| [holder(fund), day, units] }.sort

    # A note turned into shares is held from the day it converted. The note itself has no units left
    def held(company)
      PortfolioInvestment.where(entity_id: @entity.id, portfolio_company_id: company.id).includes(:fund).select { |lot| lot.net_quantity.to_d.positive? }
                         .map { |lot| [lot.fund.name, (lot.conversion_date || lot.investment_date).iso8601, lot.net_quantity.to_i] }.sort
    end

    # A line somebody else entered: these would double it
    def other_lines?(name, company)
      known = TABLES[name].to_set { |round, _day, who, *| [round, holder(who)] }
      Investment.where(portfolio_company_id: company.id).pluck(:funding_round, :investor_name).any? { |line| known.exclude?(line) } || ShareholderPosition.exists?(portfolio_company_id: company.id)
    end

    def print_lines
      TABLES.each { |name, lines| lines.each { |round, day, who, category, units, price| say("  #{name}: #{round}, #{day}, #{holder(who)} (#{category}), #{units} at #{price}") } }
    end

    def add(company, round, day, who, category, units, price)
      line = Investment.find_or_initialize_by(entity_id: @entity.id, portfolio_company_id: company.id, funding_round: round, investor_name: holder(who))
      return say("  there already: #{company.investor_name}, #{round}, #{holder(who)}") if line.persisted?

      line.update!(category:, investment_type: "Equity", currency: @entity.currency, quantity: units, price: price.to_d, investment_date: Date.iso8601(day), notes: FundBook::NOTE)
    end
  end
end
