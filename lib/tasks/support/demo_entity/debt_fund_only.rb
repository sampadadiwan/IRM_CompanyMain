class DemoEntity
  # Adds only the debt fund (CreditDesk) to a firm that is already there: irm:seed_demo_entity ONLY=debt_fund ENTITY_ID=…
  #
  # The firm's own funds must come out unchanged. What a firm shares between its funds decides the rules here:
  #   benchmark rates — one a day for the whole firm, and they set real loans' interest: a benchmark nobody uses is taken
  #   exchange rates  — the firm's own are used; made-up ones are added only when it has none for the pair
  #   loan names      — prices belong to borrower + name, so CreditDesk gives a name already taken another ending
  #   investors       — those of an earlier seed are used again, the missing ones are added with a verified KYC
  #   people          — the firm's own prepare and approve; nobody is created
  # Everything is checked before the first record, as a firm with real work in it can't be deleted and built again.
  class DebtFundOnly < DemoEntity
    NEEDS = %i[enable_funds enable_fund_portfolios enable_kycs].freeze
    AGENTS = { loan_setup_agent: "LoanSetupAgent", loan_receipts_agent: "LoanReceiptsAgent", loan_covenants_agent: "LoanCovenantsAgent", loan_review_agent: "LoanReviewAgent" }.freeze

    # Runs jobs inline and drops the delayed ones, like the full build, and never lets a message leave for a phone: these
    # people are real
    class SilentAdapter < EvergreenDemoFund::InlineDropDelayedAdapter
      TO_PHONES = %w[DeliveryMethods::WhatsApp DeliveryMethods::EmployeeWhatsApp DeliveryMethods::ExpoPush].freeze

      def enqueue(job) = TO_PHONES.include?(job.class.name) ? nil : super
    end

    def initialize(entity:, fund_name: nil, execute: false, out: $stdout)
      super(name: entity.name, currency: entity.currency, execute:, out:)
      @entity = entity
      @fund_name = fund_name.presence || "#{entity.name} Credit Fund I"
      @approver, @maker = people
    end

    # Dry run unless execute. Returns the fund (nil on a dry run)
    def run
      self.class.refuse_unless_safe!
      say("#{@execute ? 'EXECUTE' : 'DRY RUN'}: add #{@fund_name} (#{market.currency}) to #{@entity.name}, entity #{@entity.id}")
      problems = refusals
      raise "Nothing was created. #{problems.join('. ')}" if problems.any?

      print_plan
      return say("DRY RUN — nothing created. Set EXECUTE=1 to build it.") unless @execute

      quietly { build }
      print_summary
      @credit.fund
    rescue StandardError
      say("FAILED — #{@credit.fund.name} (fund #{@credit.fund.id}) is part-built. Delete that fund, not the firm") if @credit&.fund&.persisted?
      raise
    end

    def checks = [*@credit.checks, ["the firm's other funds are as they were", other_funds == @before]]

    private

    # The approver, and someone else to prepare when there is one. Investors' and advisors' logins never count
    def people
      staff = @entity.employees.where(active: true).order(:id).select { |user| user.enable_funds && !LoanPolicy.outsider?(user) }
      approver = staff.find { |user| user.has_role?(:approver) }
      admins = staff.select { |user| user.has_role?(:company_admin) }
      [approver, (admins - [approver]).first || approver]
    end

    # Every reason not to start, in words
    def refusals
      off = NEEDS.reject { |flag| @entity.permissions.set?(flag) }
      strangers = CreditDesk::FOLIOS.values.map { |name, _| local(name) }.select { |name| (known = investor(name)) && known.primary_email != seed_email(name) }
      [("The firm has no active approver who can see funds" unless @approver),
       ("Switched off for the firm: #{off.join(', ')}" if off.any?),
       ("The firm already has a fund called #{@fund_name}. Pass FUND_NAME for another" if @entity.funds.exists?(name: @fund_name)),
       ("The firm has its own investor called #{strangers.to_sentence}" if strangers.any?),
       # Each step would be posted there, dated years ago
       ("The firm has working integrations. Pause them first" if IntegrationConnection.deliverable.exists?(entity_id: @entity.id)),
       ("Every benchmark is in use in this firm" unless benchmark),
       (missing_rate if @approver)].compact
    end

    # A benchmark without rates that no loan follows, even one still being drafted. The usual one of the place comes first
    def benchmark
      @benchmark ||= begin
        followed = LoanTermsVersion.where(entity_id: @entity.id).filter_map { |version| version.terms.dig("interest", "benchmark") }
        usual = market.india? ? "Repo rate" : "SOFR"
        ([usual, *BenchmarkRate::BENCHMARKS].uniq - followed - BenchmarkRate.where(entity_id: @entity.id).distinct.pluck(:benchmark)).first
      end
    end

    def rates = ExchangeRate.entity_wide.where(entity_id: @entity.id)
    def pairs = [[market.foreign, market.currency], [market.currency, market.foreign]]
    def no_rates? = pairs.all? { |from, to| rates.where(from:, to:).none? }

    # Older made-up rates in front of the firm's own would change how it values old dates, so they are asked for instead
    def missing_rate
      return if no_rates?

      first_use = @quarters[4]
      short = pairs.reject { |from, to| rates.exists?(from:, to:, as_of: ..first_use) }
      "Add an exchange rate for #{short.map { |pair| pair.join(' to ') }.to_sentence} dated #{first_use} or earlier" if short.any?
    end

    def investor(name) = @entity.investors.find_by(investor_name: name)

    def build
      @before = other_funds
      switch_on_loans
      create_exchange_rates if no_rates?
      find_investors
      @credit = credit_desk
      # The same story as the full build, with only this fund in it
      steps = [*@credit.events, *@quarters.drop(1).map { |quarter_end| [quarter_end, -> { @credit.close_quarter(quarter_end) }] }, [@today, -> { @credit.open_items }]]
      steps.sort_by.with_index { |(date, _), i| [date, i] }.map(&:last).each(&:call)
    end

    # What the admin's Enable debt funds switch does, and the four loan agents. The other agents are left as they are
    def switch_on_loans
      @entity.permissions.set(:enable_debt_funds)
      AGENTS.each_key { |flag| @entity.support_agents.set(flag) }
      @entity.save!(validate: false)
      agents = SupportAgent.where(entity_id: @entity.id, agent_type: AGENTS.values)
      SupportAgentsSetupService.new(@entity.id, output: Logger.new(IO::NULL)).call if agents.count < AGENTS.size
      agents.reset.each { |agent| agent.update!(enabled: true) }
    end

    def find_investors
      CreditDesk::FOLIOS.each_value do |story_name, _|
        lp = lps.values.find { |one| one[:name] == local(story_name) }.merge(kyc: :verified)
        known = investor(lp[:name])
        next create_investor(lp) unless known

        @investors[lp[:name]] = known
        @kycs[lp[:name]] = InvestorKyc.where(entity: @entity, investor: known).order(:id).first || create_kyc(known, lp)
      end
    end

    def credit_desk
      CreditDesk.new(book: book_for, entity: @entity, name: @name, investors: @investors, kycs: @kycs, maker: @maker, approver: @approver,
                     quarters: @quarters, today: @today, say: method(:say), fund_name: @fund_name, benchmark:)
    end

    # The figures that would move if this build touched another fund: rows and totals of money, holdings and ledger
    def other_funds
      ids = @entity.funds.where.not(name: @fund_name).order(:id).pluck(:id)
      [@entity.funds.where(id: ids).order(:id).pluck(:id, :committed_amount_cents, :call_amount_cents, :collected_amount_cents, :distribution_amount_cents),
       AggregatePortfolioInvestment.where(fund_id: ids).order(:id).pluck(:id, :quantity, :fmv_cents, :cost_of_remaining_cents),
       AccountEntry.where(entity_id: @entity.id, fund_id: ids).group(:fund_id).count, FundRatio.where(fund_id: ids).group(:fund_id).count]
    end

    # Overrides the full build's: jobs, but none that reach a phone
    def queue_adapter = SilentAdapter.new(->(_) {})

    def print_plan
      say("  #{CreditDesk::LOANS.size} loans made and 2 being prepared, with their papers and a bank statement; #{@quarters.size - 5} quarters closed")
      say("  Prepared by #{@maker.full_name}, approved by #{@approver.full_name}")
      say("  Floating loan on #{benchmark}, which nothing in this firm uses")
      say("  Exchange rates #{market.foreign}/#{market.currency}: #{no_rates? ? 'made up, as the firm has none' : "the firm's own"}")
      CreditDesk::FOLIOS.each_value { |name, _| say("  Investor #{local(name)}: #{investor(local(name)) ? 'already there' : 'to be added'}") }
      credit_issues.each { |where, what| say("    #{local(where)}: #{what}") }
    end

    def print_summary
      say("\nDone: #{@credit.fund.name} — /funds/#{@credit.fund.id}?tab=loans-tab\n  #{@credit.book.headline}\n  Checks:")
      print_checks(checks)
    end
  end
end
