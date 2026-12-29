require "active_support/testing/time_helpers"

class DemoEntity
  # The firm's closed-ended debt fund: calls money, lends it, collects interest, pays it out, and closes each quarter.
  # The fund itself is an ordinary FundBook. This file adds the loans, and every loan step goes through the app's own service,
  # so dues, overdue amounts, income, values and loan ratios are the app's figures.
  #
  # Two things to know:
  #   the clock  — loan services compare dates with today (a payment is late, a quarter has ended). So each step runs with the
  #                clock set to its own day (#on_day), or History would say a payment was "600 days late" when it was a week.
  #   the income — the quarter close can't read loans, so the interest and fees received are entered on the fund once a quarter,
  #                as an accounts team does (#book_loan_income). The amount is added up from the loan receipts.
  #
  # Not built: a fund ledger for this fund, and tax withheld by borrowers.
  class CreditDesk
    include ActiveSupport::Testing::TimeHelpers

    NOTE = FundBook::NOTE
    INCOME = "Interest and Fees on Loans".freeze
    # folio => [investor, crores]
    FOLIOS = { "BC1-001" => ["Bharat Pension Trust", 40], "BC1-002" => ["Vridhi Insurance Co Ltd", 30], "BC1-003" => ["Silverline Fund of Funds", 20],
               "BC1-004" => ["Priya Raman", 5], "BC1-GP" => ["Banyan Ridge Sponsor LLP", 5] }.freeze

    # crores: loan amount. start: days after the fund's first quarter end. rate: % a year, or the spread over the benchmark.
    # value: % of what is owed the loan is worth at the last four quarter ends (100 before that)
    # stops: the payments (1 = the first) the borrower misses; nil at the end means "and all later ones"
    LOANS = {
      nila: { borrower: "Nila Foods Pvt Ltd", name: "14% Secured NCD", crores: 18, start: 32, rate: 14, fee: 0.15, sector: "Food processing" },
      vela: { borrower: "Vela Solar Pvt Ltd", name: "18% Mezzanine Loan", crores: 4, start: 41, rate: 18, sector: "Renewable energy", stops: 2.., value: [60, 100, 100, 100] },
      kaveri: { borrower: "Kaveri Logistics Pvt Ltd", name: "Floating Rate Term Loan", crores: 12, start: 55, spread: 9, sector: "Logistics", repaid: "equal" },
      orion: { borrower: "Orion Textiles Ltd", name: "16% Term Loan", crores: 5, start: 60, rate: 16, sector: "Textiles", penal: 2, stops: 4.., value: [100, 90, 65, 60] },
      tapti: { borrower: "Tapti Packaging Pvt Ltd", name: "15% Capex Loan", crores: 10, start: 189, rate: 15, sector: "Packaging", drawn: 3, value: [100, 100, 98, 97] },
      mira: { borrower: "Mira Hospitals Ltd", name: "12% NCD with 3% PIK", crores: 8, start: 227, rate: 12, pik: 3, sector: "Healthcare" },
      mandovi: { borrower: "Mandovi Hotels Pvt Ltd", name: "15% Term Loan", crores: 8, start: 232, rate: 15, sector: "Hospitality", stops: 2..3, value: [100, 88, 90, 92] },
      straits: { borrower: "Straits Marine Pte Ltd", name: "11% Foreign Currency Loan", foreign: true, start: 293, rate: 11, sector: "Shipping" }
    }.freeze
    # Not lent yet: one waits for the second person, one is half filled in
    WAITING = { borrower: "Sarayu Chemicals Ltd", name: "15% NCD", crores: 6, rate: 15, sector: "Chemicals" }.freeze
    DRAFT = { borrower: "Palar Ceramics Pvt Ltd", name: "Working Capital Loan", crores: 3, rate: 16, sector: "Building materials" }.freeze
    # The benchmark, quarter by quarter: falling, then flat
    BENCHMARK = [6.5, 6.25, 6.0, 5.75, 5.5].freeze
    DEBT_TO_EBITDA = [3.1, 3.4, 3.8, 4.4].freeze
    INTEREST_COVER = [2.9, 2.8, 2.8, 3.0, 2.7, 2.9, 3.1].freeze

    # What goes wrong, and when: [quarter, days, what, loan, ...]. Setup's :credit can replace this and any of the choices below
    TROUBLES = [
      # A payment missed: penal interest, then default, then half the money back and the rest given up
      [7, 46, :default, :vela, "No payment for more than 90 days. The project company has stopped operating"], [8, 30, :settle, :vela, 0.6],
      [8, 40, :write_off, :vela, "Settled at 60%. Nothing else is left to recover from the plant"], [9, 50, :recover, :vela, 0.1],
      [8, 20, :draw, :tapti, 3], [9, 40, :penal, :orion],
      [9, 69, :restructure, :mandovi, "Hotel closed for repairs for two quarters. The unpaid interest is added to the loan"],
      [9, 70, :default, :orion, "Payments stopped in March quarter. Lender meeting held, security being enforced"],
      [10, 12, :watch, :tapti, "Debt to EBITDA covenant breached. Monthly calls with the finance head"]
    ].freeze
    # What each loan has come to by today
    STATES = { nila: %w[active performing], vela: %w[closed default], kaveri: %w[active performing], orion: %w[active default], tapti: %w[active watch],
               mira: %w[active performing], mandovi: %w[active restructured], straits: %w[active performing] }.freeze
    # Tested every quarter: a loan, its promise, and the figures the borrower sent in (one fewer than the tests due: that one is awaited)
    COVENANTS = [
      { loan: :nila, name: "Interest cover", plain_words: "Earnings must be at least twice the interest", compare: "at_least", limit_value: "2", warning_value: "2.25", figures: INTEREST_COVER },
      { loan: :nila, name: "Audited accounts", kind: "document", plain_words: "Send the audited accounts every year", frequency: "yearly" },
      { loan: :tapti, name: "Debt to EBITDA", plain_words: "Debt must stay within 4 times yearly earnings", compare: "at_most", limit_value: "4", warning_value: "3.6", cure_days: "45",
        figures: DEBT_TO_EBITDA, note: "Raw material prices rose faster than the contracts allow" }
    ].freeze
    STORY = { folios: FOLIOS, loans: LOANS, waiting: WAITING, draft: DRAFT, benchmarks: BENCHMARK, troubles: TROUBLES, states: STATES, covenants: COVENANTS,
              classes: [["Class A", 1.5, 15, false], ["Class B", 0, 0, true]], hurdle: 0.08, fee_on: :commitment, catch_up: true, calls: [45, 30], call_outcomes: {},
              # Loans whose newest payment came in half; crores drawn on the bank for a few weeks, and still open; the loan part of which is to be written off
              half_paid: [:kaveri], bank: { limit: 10, rate: 9.5, bridge: 3, open: 3 }, ask_write_off: :orion, payouts: [6, 8, 10] }.freeze

    attr_reader :book, :entity, :market

    delegate :fund, to: :book

    # benchmark: what the floating loan follows, when not the usual one of the place
    # book: a FundBook not opened yet; quarters: DemoEntity's twelve; investors, kycs: by name
    def initialize(book:, entity:, name:, investors:, kycs:, maker:, approver:, quarters:, today:, say:, fund_name: "#{name} Credit Fund I", benchmark: nil, changes: {})
      @plan = STORY.merge(changes)
      @book = book
      @entity = entity
      @market = book.market
      @fund_name = fund_name
      @benchmark = benchmark
      @investors = investors
      @kycs = kycs
      @maker = maker
      @approver = approver
      @quarters = quarters
      @today = today
      @say = say
      @loans = {}
    end

    # The quarter end the fund opens after: seven finished quarters of life
    def eve = @quarters[4]

    # [date, what happens], for DemoEntity#story. Quarter ends are separate (#close_quarter)
    def events
      q = @quarters
      [[eve + 10.days, -> { open_fund(eve + 10.days) }], *lending, *collections,
       # The bank pays for Tapti's first draw until the investors' money arrives, so nothing is owed at the quarter end
       [q[6] + 5.days, -> { facility }], [q[6] + 8.days, -> { @bridge = borrow(@plan[:bank][:bridge], q[6] + 8.days, q[6] + 60.days) }],
       [q[6] + 10.days, -> { call("Call 2 — Second tranche of loans", @plan[:calls].last, q[6] + 10.days) }],
       [q[6] + 30.days, -> { repay_bridge(q[6] + 30.days) }],
       *@plan[:troubles].map { |quarter, days, what, key, *more| [q[quarter] + days.days, -> { trouble(what, key, *more) }] },
       *@plan[:payouts].map { |i| [q[i] + 35.days, -> { pay_out(q[i] + 35.days) }] }]
        .map { |date, step| [date, -> { on_day(date, &step) }] }
    end

    # Values, the loans' own period close (maker, then checker), then the fund's quarter close, which reads both
    def close_quarter(quarter_end)
      return unless @book.fund

      on_day(quarter_end) do
        test_covenants(quarter_end)
        close_loans(quarter_end)
        book_loan_income(quarter_end)
      end
      @book.close_quarter(quarter_end)
      @say.call("  #{fund.name} · loans: #{money(outstanding_loans.sum { |loan| in_fund(loan, loan.outstanding_cents) })} lent, " \
                "#{money(LoanInterestInValue.cents(fund, quarter_end))} interest receivable")
    end

    # What is on the desk this week
    def open_items
      waiting = add_loan(@plan[:waiting], @today + 20.days)
      submit(waiting)
      draft = add_loan(@plan[:draft], @today + 45.days)
      borrow(@plan[:bank][:open], @today - 20.days, @today + 40.days) if @plan[:bank][:open]
      ask_write_off(loan(@plan[:ask_write_off])) if @plan[:ask_write_off]
      # What the app does every morning: overdue amounts, suggested statuses and missed covenant tests
      LoanDailyJob.perform_now(@entity.id)
      # Last, as the bank statement holds what is unpaid today
      @papers = LoanPapers.new(fund:, loans: @loans.transform_values(&:reload), draft:, market:, maker: @maker, today: @today, tested_on: @quarters.last,
                              covenants: @plan[:covenants])
      @papers.file_all
    end

    # Part of a loan in default is to be given up: asked for, not yet agreed
    def ask_write_off(loan)
      ok!(LoanCreditDecider.request(loan, kind: "write_off", user: @maker, attrs: { effective_on: @today, amount_cents: (loan.outstanding_cents / 4).round,
                                                                                    reason: "Stock given as security was sold; this part has no cover left" }), "Write-off request")
    end

    # Everything that must hold, as [what, ok?]
    def checks
      @loans.each_value(&:reload)
      wanted = @plan[:states]
      off = wanted.reject { |key, states| [loan(key).status, loan(key).credit_status] == states }.keys
      [*@book.checks,
       ["Loans shows on the fund", LoanPolicy.new(@maker, Loan.new(fund:, entity: @entity)).index?],
       ["every loan is in the state the story says#{" (not: #{off.join(', ')})" if off.any?}", off.empty?],
       ["each holding costs what was lent less what was repaid or written off", @loans.values.all? { |loan| cost_right?(loan) }],
       ["the income entered on the fund equals the loan receipts", (@book.raw(FundBook::RAW_INCOME, @quarters.last) - received_income(..@quarters.last)).abs < 100],
       ["every finished quarter of the loans is closed", LoanPeriodClose.locked.where(fund:).pluck(:period_to).sort == @quarters.drop(5)],
       ["interest receivable counts in the fund's value", LoanInterestInValue.cents(fund, @quarters.last).positive?],
       ["the loan ratios are there", FundRatio.where(fund:, end_date: @quarters.last, label: DebtRatioDefinitions::LABEL).any?],
       ["one loan waits for approval and one is a draft", fund_loans.where(status: %w[submitted draft]).pluck(:status).sort == %w[draft submitted]],
       *@papers.checks]
    end

    def fund_loans = Loan.where(fund_id: fund.id)

    private

    # ---------- The fund ----------

    def open_fund(date)
      @book.open(name: @fund_name, start: date, details: "Closed-ended private credit fund: secured loans to mid-market companies",
                 **@plan.slice(:classes, :hurdle, :fee_on, :catch_up))
      # What the fund's Edit › Features › Loans switch does
      fund.features.set(:enable_loans)
      fund.save!
      # The setup may name the unit class; otherwise the sponsor's folio holds the sponsor's class
      @plan[:folios].each do |folio_id, (investor, crores, unit)|
        @book.commit(folio_id, investor: @investors.fetch(local(investor)), kyc: @kycs.fetch(local(investor)), amount_cents: crores * cr, date:,
                               unit: unit || (folio_id.end_with?("GP") ? "Class B" : "Class A"))
      end
      call("Call 1 — First tranche of loans", @plan[:calls].first, date)
    end

    def call(name, pct, date)
      made = @book.call(name, pct:, call_date: date, due_date: date + 15.days, closes: ["First Close"])
      # Settling records money a few days after the call, so the clock moves on with it
      on_day(date + 15.days) { @book.settle(made, @plan[:call_outcomes]) }
    end

    # All the cash interest received, and the principal repaid, since the last time
    def pay_out(date)
      offer = LoanInterestDistribution.new(fund, user: @maker).offer
      repaid = sales.where(investment_date: ..date).sum(:amount_cents)
      principal = repaid - @paid_principal.to_i
      number = (@payouts = @payouts.to_i + 1)
      made = @book.distribute("Distribution #{number} — Loan interest and repayments", date:, income_cents: offer.cash.round, cost_cents: principal.round)
      raise "Distribution #{number}: the interest was not marked as paid out" unless LoanInterestDistribution.claim(made, upto: offer.upto, user: @maker)

      @paid_principal = repaid
    end

    def sales = fund.portfolio_investments.where(quantity: ...0)

    # ---------- Lending ----------

    def lending
      @plan[:loans].map do |key, plan|
        date = starts_on(plan)
        [date, lambda {
          loan = @loans[key] = add_loan(plan, date)
          submit(loan)
          ok!(LoanTermsAction.approve(loan.latest_version, user: @approver), "Approve #{loan}")
          lend(loan.reload, plan[:drawn] ? plan[:drawn] * cr : loan.commitment_cents, date)
          covenants(key)
          @say.call("  #{fund.name} · lent to #{loan.borrower_name}")
        }]
      end
    end

    def starts_on(plan) = eve + plan[:start].days
    def loan(key) = @loans.fetch(key).reload
    def outstanding_loans = fund_loans.where(status: "active").to_a.select { |loan| loan.outstanding_cents.positive? }

    # Steps 1 to 3 of Add loan: the borrower, the terms, saved as a draft
    def add_loan(plan, date)
      borrower = EvergreenDemoPortfolio.portfolio_company(@entity, local(plan[:borrower]))
      borrower.update!(sector: plan[:sector]) if borrower.sector.blank?
      loan = Loan.new(fund:, entity_id: @entity.id, name: free_name(borrower, plan[:name]), portfolio_company: borrower, currency: plan[:foreign] ? market.foreign : market.currency)
      saved = as_request { LoanCreator.call(loan, user: @maker) }
      raise "Loan #{plan[:name]}: #{loan.errors.full_messages.to_sentence}" unless saved

      cents = plan[:foreign] ? market.foreign_commitment_cents : plan[:crores] * cr
      version = loan.latest_version
      ok!(LoanTermsAction.save(version, { terms: terms(plan, cents, date) }, user: @maker), "Terms of #{loan}")
      LoanTermsAction.keep_commitment(version, loan)
      loan.reload
    end

    # "14% Secured NCD", or "14% Secured NCD - Series 2" when another fund of the firm lent under that name
    def free_name(borrower, name)
      taken = InvestmentInstrument.where(entity_id: @entity.id, portfolio_company_id: borrower.id).pluck(:name)
      (1..).lazy.map { |n| n == 1 ? name : "#{name} - Series #{n}" }.find { |one| taken.exclude?(one) }
    end

    def terms(plan, cents, date)
      interest = if plan[:spread]
                   { type: "floating", benchmark:, spread_pct: plan[:spread].to_s, frequency: "quarterly", method: "act365" }
                 else
                   { type: "fixed", rate_pct: plan[:rate].to_s, pik_rate_pct: plan[:pik]&.to_s, frequency: "quarterly", method: "equal" }
                 end
      LoanTerms.normalize(issue_on: date.iso8601, maturity_on: (date >> 36).iso8601, principal: { face_value: major(cents) }, interest:,
                          repayment: { type: plan[:repaid] || "bullet" }, penal_rate_pct: plan[:penal]&.to_s, fees: { upfront: plan[:fee] && major((plan[:fee] * cr).round) })
    end

    def submit(loan) = ok!(LoanTermsAction.submit(loan.latest_version, user: @maker), "Send #{loan} for approval")

    def lend(loan, cents, date)
      ok!(LoanDrawRecorder.call(loan, drawn_on: date, amount_cents: cents, client_token: SecureRandom.uuid, user: @maker), "Draw on #{loan}")
    end

    def draw(key, crores, date) = lend(loan(key), crores * cr, date)

    # India's floating loans follow the central bank's repo rate
    def benchmark = @benchmark || (market.india? ? "Repo rate" : "SOFR")

    # ---------- Money in ----------

    # Every payment date up to today, for every loan: three months apart, counted from the loan's first day
    def collections
      @plan[:loans].flat_map do |key, plan|
        start = starts_on(plan)
        dates = (0..).lazy.map { |i| start >> (3 * i) }.take_while { |date| date <= @today }.to_a
        dates.each_with_index.map { |date, i| [date, -> { payment_day(key, plan, i, date, last: i == dates.size - 1) }] }
      end
    end

    # i: 0 is the first day, when only an upfront fee is due
    def payment_day(key, plan, number, date, last:)
      # The new period's rate first, as on the real screen; the payment due today used the rate of three months ago
      benchmark_rate(date, number) if plan[:spread]
      return if plan[:stops]&.cover?(number)

      # Someone paid only half of the newest payment, so the Overview has an overdue amount that is not a default
      collect(loan(key), date, share: last && @plan[:half_paid].include?(key) ? 0.5 : 1)
    end

    def benchmark_rate(date, number)
      rate = BenchmarkRate.create!(entity: @entity, benchmark:, rate_on: date, rate_pct: @plan[:benchmarks][number] || @plan[:benchmarks].last)
      LoanRateApplier.call(rate)
    end

    def collect(loan, date, share: 1)
      due = loan.loan_dues.live.unpaid.where(due_on: ..date).to_a.sum(&:unpaid_cents)
      return unless due.positive?

      receive(loan, date, (due * share.to_d).round)
    end

    def receive(loan, date, cents, treat_as: nil)
      attrs = { received_on: date, cash_cents: cents, tax_cents: 0, reference: "UTR#{loan.id}#{date.strftime('%Y%m%d')}", client_token: SecureRandom.uuid, treat_as: }
      ok!(LoanReceiptPoster.call(loan.reload, attrs, user: @maker), "Receipt from #{loan.borrower_name}")
    end

    # ---------- Loans in trouble ----------

    # Asked for by the maker, agreed by the checker
    def decide(key, kind, **attrs)
      LoanPositionRefresher.call(loan(key))
      sent = ok!(LoanCreditDecider.request(loan(key), kind:, user: @maker, attrs:), "#{kind} of #{loan(key).borrower_name}")
      return sent if sent.decision.approved?

      ok!(LoanCreditDecider.approve(sent.decision, user: @approver), "Approve #{kind} of #{loan(key).borrower_name}")
    end

    # One step of the plan's :troubles
    def trouble(what, key, *more)
      case what
      when :default then default(key, *more)
      when :settle then settle(key, *more)
      when :write_off then write_off(key, *more)
      when :recover then recover(key, *more)
      when :draw then draw(key, *more, Time.zone.today)
      when :penal then charge_penal_interest(key)
      when :restructure then restructure(key, *more)
      when :watch then decide(key, "watch", reason: more.first)
      end
    end

    def default(key, reason) = decide(key, "default", effective_on: Time.zone.today, reason:)

    # Part of the loan comes back when the security is sold, all of it counted as principal
    def settle(key, share) = receive(loan(key), Time.zone.today, (loan(key).outstanding_cents * share.to_d).round, treat_as: "settlement")

    def write_off(key, reason)
      decide(key, "write_off", effective_on: Time.zone.today, amount_cents: loan(key).outstanding_cents, reason:)
    end

    # A little money after everybody had given up
    def recover(key, crores) = receive(loan(key), Time.zone.today, (crores * cr).round, treat_as: "recovery")

    # The missed payments are added to the loan, and the borrower pays again from the next one
    def restructure(key, reason)
      loan = loan(key)
      LoanPositionRefresher.call(loan)
      sent = LoanRestructureInputs.call(loan, { value: major((loan.outstanding_cents * 0.9).round) }, choice: "add")
      decide(key, "restructure", **sent, effective_on: Time.zone.today, reason:)
    end

    # As the Add a charge popup suggests it, with the app's own sum
    def charge_penal_interest(key)
      loan = loan(key)
      found = LoanChargeRecorder.suggest(loan, on: Time.zone.today) || raise("#{loan.borrower_name}: no penal interest to charge")
      attrs = { charge_type: "penal_interest", amount_cents: found.amount_cents, due_on: Time.zone.today, charge_reason: "Penal interest on the missed payment", client_token: SecureRandom.uuid }
      ok!(LoanChargeRecorder.call(loan, attrs, user: @maker), "Penal interest")
    end

    # ---------- Covenants ----------

    def covenants(key)
      @plan[:covenants].select { |plan| plan[:loan] == key }.each do |plan|
        covenant(key, **plan.except(:loan, :figures, :note), next_test_on: plan[:kind] == "document" ? @today + 30.days : next_quarter_end)
      end
    end

    def next_quarter_end = Time.zone.today.end_of_quarter

    def covenant(key, next_test_on:, **sent)
      figure = sent[:kind] == "document" ? {} : { kind: "figure", unit: "x", frequency: "quarterly" }
      record = LoanCovenant.new(loan: loan(key), entity_id: @entity.id)
      ok!(LoanCovenantEditor.save(record, { **figure, **sent, next_test_on: next_test_on.iso8601 }, user: @maker), sent[:name])
    end

    # A result the borrower has not sent in yet is still to be recorded
    def test_covenants(quarter_end)
      @plan[:covenants].select { |plan| plan[:figures] }.each do |plan|
        covenant = @loans[plan[:loan]]&.loan_covenants&.find_by(name: plan[:name])
        next unless covenant&.next_test_on == quarter_end

        value = plan[:figures][covenant.loan_covenant_tests.count] or next
        broken = plan[:compare] == "at_most" ? value > plan[:limit_value].to_d : value < plan[:limit_value].to_d
        # Time to put it right, where the promise gives any
        fix_by = quarter_end + plan[:cure_days].to_i.days if broken && plan[:cure_days]
        attrs = { test_on: quarter_end.iso8601, answer: "figure", value: value.to_s, fix_by: fix_by&.iso8601, note: (plan[:note] if fix_by) }
        ok!(LoanCovenantRecorder.call(covenant, attrs, user: @maker), "#{plan[:name]} on #{quarter_end}")
      end
    end

    # ---------- The fund's own borrowing ----------

    def facility
      @facility = FundFacility.create!(fund:, entity_id: @entity.id, lender_name: local("Narmada Bank"), currency: market.currency, limit_cents: @plan[:bank][:limit] * cr, rate_pct: @plan[:bank][:rate],
                                       ends_on: @today + 1.year, user: @maker)
    end

    def borrow(crores, date, due_on)
      ok!(FundBorrowingRecorder.draw(@facility, { drawn_on: date, due_on:, amount_cents: crores * cr, client_token: SecureRandom.uuid }, user: @maker), "Bank draw").record
    end

    def repay_bridge(date)
      interest = (@bridge.amount_cents * @plan[:bank][:rate].to_d / 100 * (date - @bridge.drawn_on).to_i / 365).round
      ok!(FundBorrowingRecorder.repay(@bridge, { paid_on: date, amount_cents: @bridge.amount_cents, interest_cents: interest, client_token: SecureRandom.uuid }, user: @maker), "Bank repayment")
      # Recording a borrowing changes no fund value, so its cost is entered like any other bill
      @book.book("Bank Charges", interest, date:)
    end

    # ---------- Quarter close ----------

    def close_loans(quarter_end)
      period = quarter_end.all_quarter
      # Only loans still owed need a value
      values = outstanding_loans.to_h { |loan| [loan.id, (LoanPositionRefresher.principal_on(loan, quarter_end) * value_pct(loan, quarter_end) / 100).round] }
      ok!(LoanCloseApprover.save_values(fund, period, values), "Loan values #{quarter_end}")
      sent = ok!(LoanCloseApprover.submit(fund, period, user: @maker), "Loan close #{quarter_end}")
      ok!(LoanCloseApprover.approve(sent.close, user: @approver), "Approve loan close #{quarter_end}")
    end

    def value_pct(loan, quarter_end)
      plan = @plan[:loans].fetch(@loans.key(loan))
      since = @quarters.last(4).index(quarter_end)
      (since && plan[:value]&.at(since)) || 100
    end

    def book_loan_income(quarter_end)
      cents = received_income(quarter_end.all_quarter)
      @book.book(INCOME, cents, date: quarter_end, type: FundBook::RAW_INCOME) if cents.positive?
      { "Legal and Professional Fees" => 0.04, "Trustee Fees" => 0.015, "Custody and Fund Accounting" => 0.015 }.each do |name, crores|
        @book.book(name, (crores * cr).round, date: quarter_end)
      end
    end

    # Interest, fees and recoveries in cash, in the fund's currency at the rate of the day they came in
    def received_income(dates)
      LoanReceipt.live.cash.where(loan_id: fund_loans.select(:id), received_on: dates).includes(:loan_receipt_matches)
                 .sum(0.to_d) { |receipt| (LoanInterestDistribution.income_of(receipt) * (receipt.exchange_rate || 1)).round }
    end

    # ---------- Small things ----------

    # Interest added to the loan is owed, but the fund paid nothing for it, so it is not in the cost
    def cost_right?(loan)
      receipts = loan.loan_receipts.live
      return true unless loan.currency == fund.currency && receipts.where("added_principal_cents > 0").none? && loan.loan_dues.live.where("pik_cents > 0").none?

      repaid = LoanReceiptMatch.live.where(loan_receipts: { loan_id: loan.id }).sum(:principal_cents) + receipts.sum(:early_principal_cents)
      cost = loan.aggregate_portfolio_investment.reload.cost_of_remaining_cents
      (cost - (loan.drawn_cents - repaid - loan.written_off_cents)).abs <= 100
    end

    def in_fund(loan, cents) = loan.currency == fund.currency ? cents : cents * market.foreign_rate(24)

    def cr = market.unit_cents
    def money(cents) = @book.money(cents)
    def local(text) = market.local(text)
    # Terms keep amounts as text in whole units, not cents
    def major(cents) = (cents.to_d / 100).to_s("F")

    # The clock at noon on a day, put back afterwards. A step may move it on by a few days itself
    def on_day(date)
      before = Time.current if @clock_set
      travel_back
      travel_to(date.in_time_zone.noon)
      outer = @clock_set
      @clock_set = true
      yield
    ensure
      travel_back
      @clock_set = outer
      travel_to(before) if outer
    end

    # Every step is its own request: what the app remembers for one request (who prepared, which funds lend) is dropped
    def as_request
      ApprovalMakerCache.reset
      LoanMadeRows.reset
      yield
    end

    # Runs on the result of a service, and stops the seed with the service's own words
    def ok!(result, label)
      raise "#{label}: #{Array(result.errors).to_sentence}" unless result.ok?

      ApprovalMakerCache.reset
      LoanMadeRows.reset
      result
    end
  end
end
