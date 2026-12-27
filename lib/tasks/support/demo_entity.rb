require_relative "evergreen_demo_portfolio"
require_relative "evergreen_demo_fund"
require_relative "portco_demo"
require_relative "demo_entity/market"
require_relative "demo_entity/statement_formulas"
require_relative "demo_entity/fund_book"
require_relative "demo_entity/portfolio_company"
require_relative "demo_entity/ledger_book"
require_relative "demo_entity/pdf_paper"
require_relative "demo_entity/compliance_desk"
require_relative "demo_entity/notification_desk"
require_relative "demo_entity/scenario_desk"
require_relative "demo_entity/deal_desk"
require_relative "demo_entity/template_desk"
require_relative "demo_entity/loan_papers"
require_relative "demo_entity/credit_desk"
require_relative "demo_entity/cap_table_desk"

# Builds ONE complete fund manager for lib/tasks/demo_data.rake (irm:seed_demo_entity): people, investors, KYCs, two closed-ended
# funds, a debt fund and an open-ended one, a portfolio with KPIs, what-if scenarios, side letters, tasks, deals, and every AI feature switched on.
#
# Why it exists: the older irm:generate* tasks fill tables with unrelated random rows, so totals do not tie, ratios are blank and
# no screen tells a story. Here one story is played forward in date order (calls → receipts → purchases → quarter closes →
# exits → payouts) and the app works out every derived figure (see FundBook). The trouble real funds run into is planted on
# purpose and listed by #issues, so a demo or a tester knows what to look for.
#
# Not one transaction: remittances and payouts are made by jobs (run inline), so a failure leaves a part-built entity; the error
# names it. Re-run after deleting it, or with another ENTITY_NAME.
class DemoEntity
  DEFAULT_NAME = "Banyan Ridge Capital".freeze
  MODEL = "gemini-helium".freeze
  NOTE = FundBook::NOTE
  PROD_COPY_PORT = 33_066

  # Switched off on purpose, with the reason printed at the end:
  #   enable_ckyc         — the app refuses it without a tested live CKYC connection
  #   enable_passkey_sudo — blocks every approve and delete until the user enrols a passkey, so the demo login could do neither
  #   enable_unused       — a retired bit
  LEFT_OFF = { enable_ckyc: "needs a tested live CKYC connection", enable_unused: "retired flag",
               enable_passkey_sudo: "blocks approvals and deletes until the user enrols a passkey (PASSKEY_SUDO=1 switches it on)" }.freeze

  # folio => investor, crores (see Market for other currencies; foreign: commits in another currency), close, KYC state. The KYC states cover what compliance deals with:
  #   verified / expired / aml (name match to clear) / draft (half-filled) / not_sent
  LPS = {
    "BR1-001" => { name: "Bharat Pension Trust", crores: 60, kyc: :verified, city: "New Delhi" },
    "BR1-002" => { name: "Vridhi Insurance Co Ltd", crores: 50, kyc: :verified, city: "Mumbai" },
    "BR1-003" => { name: "Ganga Endowment Fund", crores: 35, kyc: :verified, city: "Varanasi" },
    "BR1-004" => { name: "Iyer Family Office", crores: 20, kyc: :expired, city: "Chennai" },
    "BR1-005" => { name: "Malhotra Holdings Pvt Ltd", crores: 15, kyc: :verified, city: "Gurugram" },
    "BR1-006" => { name: "Priya Raman", crores: 5, kyc: :verified, city: "Bengaluru", individual: true },
    "BR1-007" => { name: "Coromandel Capital LLP", crores: 10, kyc: :aml, city: "Hyderabad" },
    "BR1-008" => { name: "Vikram Bose", foreign: true, kyc: :verified, city: "Singapore", individual: true, residency: "foreign" },
    "BR1-009" => { name: "Seshadri Family Trust", crores: 10, kyc: :verified, city: "Coimbatore" },
    "BR1-GP" => { name: "Banyan Ridge Sponsor LLP", crores: 5, kyc: :verified, city: "Mumbai", unit: "Class B", category: "GP" },
    "BR1-010" => { name: "Silverline Fund of Funds", crores: 35, kyc: :draft, city: "Mumbai", close: "Second Close" }
  }.freeze
  # Buys half of Seshadri's folio in a secondary; has not been sent its KYC form yet
  SECONDARY_BUYER = { name: "Nilgiri Holdings Pvt Ltd", kyc: :not_sent, city: "Ooty" }.freeze
  # Fund II: existing investors coming back, in crores
  FUND_TWO = { "BR2-001" => ["Bharat Pension Trust", 80], "BR2-002" => ["Vridhi Insurance Co Ltd", 60],
               "BR2-003" => ["Silverline Fund of Funds", 50], "BR2-GP" => ["Banyan Ridge Sponsor LLP", 10] }.freeze

  attr_reader :entity, :fund_one, :fund_two, :credit, :market

  delegate :local, to: :market

  # currency: the firm's and its funds' main currency (Market::CURRENCIES).
  # gemini_key: overrides the app's own key (Rails credentials). open_fund: also build the open-ended fund; debt_fund: the credit fund.
  def initialize(name: DEFAULT_NAME, currency: "INR", execute: false, gemini_key: nil, open_fund: true, debt_fund: true, passkey_sudo: false, password: "password", out: $stdout)
    @name = name
    @market = Market.new(currency)
    @cr = @market.unit_cents
    @execute = execute
    # CapHive's own Gemini key is where LlmService falls back to; it is copied to the firm because Jarvis reads the FIRM's key only
    @gemini_key = gemini_key.presence || Rails.application.credentials["GOOGLE_GEMINI_API_KEY"]
    @open_fund = open_fund
    @debt_fund = debt_fund
    @left_off = passkey_sudo ? LEFT_OFF.except(:enable_passkey_sudo) : LEFT_OFF
    @password = password
    @out = out
    @today = Time.zone.today
    # The last 12 finished quarters, oldest first: the fund opens just after the first one
    @quarters = PortcoDemo.quarter_ends(@today)
    @investors = {}
    @kycs = {}
    @companies = {}
  end

  # Dry run unless execute. Returns the entity (nil on a dry run).
  def run
    self.class.refuse_unless_safe!
    print_plan
    return say("DRY RUN — nothing created. Set EXECUTE=1 to build it.") unless @execute

    raise "Entity #{@name.inspect} already exists (id #{existing.id}) — delete it or pass ENTITY_NAME" if existing
    raise "No Gemini key: pass GEMINI_API_KEY=… or add GOOGLE_GEMINI_API_KEY to the Rails credentials" if @gemini_key.blank?

    quietly do
      build
      # A fund that deals in units every month, next to the two closed-ended ones
      build_open_fund if @open_fund
      # After every purchase, sale and split, in all the equity funds
      cap_tables
      document_templates
      # Last: the open-ended fund has templates too
      custom_notifications
    end
    print_summary
    @entity
  rescue StandardError
    say("FAILED — entity #{@entity.id} (#{@entity.name}) is part-built; delete it from /admin/entities") if @entity&.persisted?
    raise
  end

  # Never in production, never on the copy of production data (JarvisDemoSeed's rule)
  def self.refuse_unless_safe!
    raise "Demo data — never in production" if Rails.env.production?

    config = ActiveRecord::Base.connection_db_config.configuration_hash
    return unless config[:port].to_i == PROD_COPY_PORT || config[:host].to_s.include?("restored")

    raise "Refusing to seed the production-data copy (port #{PROD_COPY_PORT})"
  end

  # The planted real-world problems: [where to look, what is wrong]
  def issues
    q = @quarters
    [["BR1-005 Malhotra Holdings", "defaulted on Calls 4 and 5: overdue, nothing received"],
     ["BR1-007 Coromandel Capital", "paid only 60% of Call 4: overdue for the rest; KYC has a potential AML match"],
     ["BR1-004 Iyer Family Office", "KYC expired; Call 5 money received but not verified"],
     ["BR1-009 Seshadri Family Trust", "overpaid Call 3 by 2%; later sold half the folio to Nilgiri (BR1-011)"],
     ["BR1-002 Vridhi Insurance", "Call 5 notice was never sent, so it has not paid"],
     ["BR1-003 Ganga Endowment", "excused from Call 4 (policy exclusion); the others covered its share"],
     ["BR1-006 Priya Raman", "topped up the commitment after three calls; payout from Distribution 2 bounced"],
     ["BR1-008 Vikram Bose", "commits and pays in #{market.foreign}; its #{market.currency} value moves with the rate"],
     ["BR1-010 Silverline", "joined at the second close, so Call 1 was caught up late; KYC still a half-filled draft"],
     ["BR1-011 Nilgiri Holdings", "secondary buyer, onboarding incomplete, KYC form not sent"],
     ["Call 6 (Fund I)", "drafted, waiting for approval"], ["Distribution 3 (Fund I)", "drafted, waiting for approval"],
     ["SkillSprout EdTech", "marked down, then written off to zero; stopped reporting KPIs (last request unanswered)"],
     ["Urban Loom D2C", "no valuation after #{q[7]}; one quarterly KPI report missing"],
     ["Tandoor Express Foods", "down round; misses its budget by a fifth (red KPIs)"],
     ["SwiftRoute Logistics", "fully sold"], ["Sahaay Finserv", "40% sold; just short of budget (amber KPIs); latest KPIs wait for approval"],
     ["CareFirst Clinics", "bridge note converted into equity at a discount; one EBITDA figure restated"],
     ["Aster Labs", "held and valued in #{market.foreign}"], ["Kirana Fresh Retail", "follow-on round, 1:5 split, held by both funds (conflict of interest)"],
     ["Fund II", "young fund: fees before gains, so TVPI is below 1 (J-curve)"],
     ["Fund I statements, newest quarter", "still a draft: bank is #{market.amount(LedgerBook::BANK_CHARGE)} short (unbooked charge), directors' sitting fees not mapped, " \
                                           "journals waiting, half-written and sent back"],
     ["Compliance, Fund I", "Kirana above the LPA's single-company limit (explanation waiting for approval); IC notes late, unsigned and missing; " \
                            "Tandoor bought for more than the committee approved"],
     ["Compliance, Fund II", "this year's costs never entered, so the expense cap cannot be checked; quarterly filings overdue"],
     ["Custom notifications, Fund I", "Call 5's own notice is switched off, so the fund's is used; the side letter email skips investors without one"],
     ["Project Monsoon (deal)", "Ganga Endowment silent for three weeks with an overdue NDA; Vridhi Insurance declined on price"],
     *(@debt_fund ? credit_issues : []),
     ["Side letters", "a fee discount clause awaiting review, an MFN right, a recurring report, one overdue item"]].map { |row| row.map { |text| local(text) } }
  end

  def credit_issues
    [["Orion Textiles (loan)", "in default since it stopped paying; valued at 60%, penal interest charged, a part write-off waits for approval"],
     ["Vela Solar (loan)", "settled at 60%, the rest written off, a little recovered later"],
     ["Mandovi Hotels (loan)", "missed two payments; restructured, with the unpaid interest added to the loan"],
     ["Tapti Packaging (loan)", "on Watch: broke its debt covenant, and the newest quarter's figures have not come in"],
     ["Kaveri Logistics (loan)", "paid only half of its latest payment"],
     ["Straits Marine (loan)", "lent and repaid in #{market.foreign}"],
     ["Sarayu Chemicals, Palar Ceramics (loans)", "terms waiting for approval; terms still a draft"],
     ["Credit fund's own borrowing", "an open draw on the bank facility"]]
  end

  # Everything that must tie after the build, as [what, ok?]
  def checks
    setting = @entity.entity_setting.reload
    books = [@fund_one, @fund_two, @ledger_one, @ledger_two]
    [*books.flat_map { |book| book.checks.map { |what, ok| ["#{book.fund.name}: #{what}", ok] } },
     *(@credit ? @credit.checks : []).map { |what, ok| ["#{@credit.fund.name}: #{what}", ok] },
     *@compliance.checks.map { |what, ok| ["Compliance: #{what}", ok] },
     *no_messages_checks,
     *@notifications.checks.map { |what, ok| ["Notifications: #{what}", ok] },
     *@templates.checks.map { |what, ok| ["Templates: #{what}", ok] },
     *@scenarios.checks.map { |what, ok| ["Scenarios: #{what}", ok] },
     *@deals.checks.map { |what, ok| ["Deals: #{what}", ok] },
     *@cap_tables.checks.map { |what, ok| ["Cap tables: #{what}", ok] },
     ["Jarvis is offered to #{@maker.email}", JarvisSessionPolicy.new(@maker, JarvisSession).new?],
     ["the Support Assistant is offered to #{@maker.email}", SupportAgentPolicy.new(@maker, support_agent).support_assistant?],
     ["the firm has a Gemini key and uses #{MODEL}", setting.gemini_api_key.present? && setting.default_llm_model == MODEL],
     ["every agent is on and uses #{MODEL}", @entity.agents.any? && @entity.agents.all? { |a| a.enabled && a.llm_model == MODEL }]]
  end

  private

  # Nobody real can be emailed or messaged from this firm. example.com and .test are reserved: no mailbox exists there.
  def no_messages_checks
    accesses = InvestorAccess.where(entity: @entity)
    people = User.where(entity: @entity).or(User.where(id: accesses.select(:user_id)))
    addresses = [*people.pluck(:email), *accesses.pluck(:email), *@entity.investors.pluck(:primary_email), @entity.entity_setting.sandbox_emails]
    [["the firm is in sandbox mode, so its email goes to ops@#{domain}", @entity.entity_setting.sandbox && @entity.entity_setting.cc.blank?],
     ["every email address is a made-up one", addresses.compact_blank.all? { |address| address.match?(/@example\.com\z|\.test\z/) }],
     ["WhatsApp is off for every investor access and user, and nobody has a phone number",
      accesses.where(whatsapp_enabled: true).none? && people.where(whatsapp_enabled: true).none? &&
        [accesses, people].all? { |rows| rows.where.not(phone: [nil, ""]).none? }]]
  end

  def existing = Entity.find_by(name: @name)
  def support_agent = @entity.agents.find_by!(agent_type: "CustomerSupportAgent")
  def domain = "#{@name.parameterize}.test"
  def say(msg) = @out&.puts(msg)

  # Jobs run inline (a call's remittances must exist before they are paid); delayed jobs and mail are dropped, so nobody is emailed
  def quietly
    adapter = ActiveJob::Base.queue_adapter
    deliveries = ActionMailer::Base.perform_deliveries
    fresh_copy = ENV.fetch("ALLOCATION_FRESH_SCRATCH_DB", nil)
    ActiveJob::Base.queue_adapter = queue_adapter
    ActionMailer::Base.perform_deliveries = false
    # In development an allocation run reuses the last run's copy of the fund's data; each quarter here needs today's
    ENV["ALLOCATION_FRESH_SCRATCH_DB"] = "1"
    yield
  ensure
    ActiveJob::Base.queue_adapter = adapter
    ActionMailer::Base.perform_deliveries = deliveries
    ENV["ALLOCATION_FRESH_SCRATCH_DB"] = fresh_copy
  end

  def queue_adapter = EvergreenDemoFund::InlineDropDelayedAdapter.new(->(_) {})

  def build_open_fund
    EvergreenDemoFund.new(entity: @entity, currency: market.currency, profile: market.open_fund_profile, execute: true, out: @out).run
    @evergreen = @entity.funds.order(:id).last
    @evergreen.update!(name: "#{@name} Open-ended Fund")
  end

  # Who owns each portfolio company. Not the debt fund: its companies are borrowers
  def cap_tables
    stories = @companies.values.to_h { |record, story| [record.id, story] }
    @cap_tables = CapTableDesk.new(entity: @entity, funds: [@fund_one.fund, @fund_two.fund, @evergreen].compact, stories:, say: method(:say)).run
  end

  # Agreement, notice and statement templates on every fund; the open-ended one has a statement of its own
  def document_templates
    @templates = TemplateDesk.new(entity: @entity, funds: closed_ended_funds, open_fund: @evergreen, user: @maker, say: method(:say)).run
  end

  def closed_ended_funds = [@fund_one, @fund_two, @credit].compact.map(&:fund)

  def custom_notifications
    @notifications = NotificationDesk.new(entity: @entity, market:, funds: closed_ended_funds, open_fund: @evergreen, user: @maker, say: method(:say)).run
  end

  def build
    create_entity
    create_users
    switch_on_ai
    create_exchange_rates
    create_investors
    open_fund_one
    @credit = credit_desk if @debt_fund
    # The story, oldest event first. Order matters: a quarter close must not see later sales, and a conversion changes the
    # cost of the original holding for earlier dates too, so those quarters have to be closed before it happens.
    story.sort_by.with_index { |(date, _), i| [date, i] }.map(&:last).each(&:call)
    after_the_story
  end

  # ---------- The firm ----------

  def create_entity
    @entity = Entity.create!(name: @name, entity_type: "Investment Fund", primary_email: "ops@#{domain}", currency: market.currency, units: market.entity_units)
    (Entity.permissions.keys - @left_off.keys).each { |p| @entity.permissions.set(p) }
    Entity.support_agents.keys.map { |agent| @entity.support_agents.set(agent) }
    Entity.enabled_integrations.keys.map { |key| @entity.enabled_integrations.set(key) }
    @entity.save!(validate: false)
    sandbox_first
    say("  Entity #{@entity.id}: every module on except #{@left_off.keys.join(', ')}")
  end

  # Before any person or investor exists: mail from the screens goes to the demo mailbox, never to an investor. The sandbox covers
  # email only, so WhatsApp is switched off person by person (#new_user, #create_investors) and nobody has a phone number.
  def sandbox_first
    setting = @entity.entity_setting || @entity.build_entity_setting
    setting.assign_attributes(sandbox: true, sandbox_emails: "ops@#{domain}", sandbox_numbers: "", cc: nil, test_account: true)
    setting.save!
  end

  # Jarvis, the Support Assistant and the agents. Settings come after the permissions: a Jarvis front door is refused without them.
  def switch_on_ai
    setting = @entity.entity_setting
    setting.assign_attributes(gemini_api_key: @gemini_key, default_llm_model: MODEL, jarvis_slow_brain_model: MODEL, jarvis_front_door: "both",
                              jarvis_voice_enabled: true, mcp_enabled: true, mcp_allowed_roles_list: %w[employee company_admin])
    setting.save!
    JarvisHouseRule.create!(JarvisHouseRule::DEFAULTS.merge(entity: @entity, updated_by: @maker, briefing_kinds: JarvisBriefingKinds::ALL))
    SupportAgentsSetupService.new(@entity.id, output: Logger.new(IO::NULL)).call
    @entity.agents.find_each { |agent| agent.update!(enabled: true, llm_model: MODEL) }
    say("  AI: #{@entity.agents.count} agents, Jarvis and the Support Assistant on #{MODEL}")
  end

  # Maker, checker and an analyst without approval rights: approvals need two people
  def create_users
    @maker = new_user("Meera", "Krishnan", "meera", %i[company_admin])
    @approver = new_user("Arjun", "Rao", "arjun", %i[company_admin approver])
    @analyst = new_user("Kabir", "Shah", "kabir", [])
    # Who is told about compliance findings and unlocked statements
    @analyst.update_columns(tag_list: "Compliance")
    @maker.update_columns(tag_list: "FundAccounting")
  end

  def new_user(first_name, last_name, login, roles)
    user = User.create!(entity: @entity, first_name:, last_name:, email: "#{login}@#{domain}", password: @password, whatsapp_enabled: false,
                        accept_terms: true, permissions: User.permissions.keys)
    roles.each { |role| user.add_role(role) }
    user
  end

  # A rate on the first of every month, the main currency sliding a little (INR: 83 to about 88 a dollar): the foreign folio and Aster Labs need one on or before
  # each commitment, receipt, payout and valuation date
  def create_exchange_rates
    month = @quarters.first.beginning_of_month
    step = 0
    while month <= @today
      rate = market.foreign_rate(step)
      ExchangeRate.create!(entity: @entity, from: market.foreign, to: market.currency, rate:, as_of: month)
      ExchangeRate.create!(entity: @entity, from: market.currency, to: market.foreign, rate: (1 / rate).round(8), as_of: month)
      month += 1.month
      step += 1
    end
  end

  # ---------- Investors and KYCs ----------

  # The constants above with the names and cities of the firm's market
  def lps = @lps ||= LPS.transform_values { |lp| localised(lp) }
  def secondary_buyer = localised(SECONDARY_BUYER)
  def localised(lp) = lp.merge(name: local(lp[:name]), city: local(lp[:city]))

  def create_investors
    [*lps.values, secondary_buyer].each { |lp| create_investor(lp) }
    say("  #{@investors.size} investors with contacts and KYCs")
  end

  # Short and stable: the investor-entity email lock name (MySQL GET_LOCK) is capped at 64 characters
  def seed_email(name) = "demo+#{Digest::MD5.hexdigest(name).first(10)}@example.com"

  def create_investor(lp)
    email = seed_email(lp[:name])
    firm = Entity.find_by(primary_email: email) || Entity.create!(name: lp[:name], entity_type: "Investor", primary_email: email)
    investor = @entity.investors.create!(investor_name: lp[:name], investor_entity: firm, category: lp[:category] || "LP", primary_email: email, city: lp[:city])
    @investors[lp[:name]] = investor
    @kycs[lp[:name]] = create_kyc(investor, lp)
    # The person who logs in for the investor; the access row creates the user
    first, last = lp[:name].split(" ", 2)
    access = InvestorAccess.create!(entity: @entity, investor:, email: "lp+#{Digest::MD5.hexdigest("#{@name}#{lp[:name]}").first(10)}@example.com",
                                    first_name: first, last_name: last, approved: lp[:kyc] != :not_sent, whatsapp_enabled: false)
    # InvestorAccess#update_user switches WhatsApp on for every user it creates
    access.user.update_columns(whatsapp_enabled: false)
  end

  def create_kyc(investor, lp)
    digest = Digest::MD5.hexdigest(lp[:name])
    tax_number, bank_code = market.tax_and_bank_code(digest)
    kyc = InvestorKyc.new(entity: @entity, investor:, full_name: lp[:name], kyc_type: lp[:individual] ? "individual" : "non_individual",
                          residency: lp[:residency] || "domestic", submission_status: "not_sent", birth_date: Date.new(1980, 4, 12))
    # A form never sent has nothing filled in; a draft has the tax id and address but no bank details
    kyc.assign_attributes(PAN: tax_number, address: "1 Demo Street, #{lp[:city]}", corr_address: "1 Demo Street, #{lp[:city]}", submission_status: "draft_saved") unless lp[:kyc] == :not_sent
    if %i[verified expired aml].include?(lp[:kyc])
      kyc.assign_attributes(bank_name: "Demo Bank", bank_branch: lp[:city], bank_account_type: "Current", bank_account_number: digest.to_i(16).to_s.last(12),
                            ifsc_code: bank_code, submission_status: lp[:kyc] == :aml ? "completed" : "verified",
                            expiry_date: lp[:kyc] == :expired ? @today - 20.days : @today + 2.years)
    end
    kyc.skip_cf_before_save = true
    # As the fund team's own Save does: an incomplete KYC can be kept
    kyc.save!(validate: false)
    # Written last and directly: no screening provider is called for made-up people
    kyc.update_columns(aml_status: lp[:kyc] == :aml ? "potential_match" : "no_match") unless %i[not_sent draft].include?(lp[:kyc])
    kyc
  end

  # ---------- The story ----------

  def book_for = FundBook.new(entity: @entity, market:, maker: @maker, approver: @approver, say: method(:say))

  # The debt fund: its loans and their troubles are played in the same story, by date
  def credit_desk
    CreditDesk.new(book: book_for, entity: @entity, name: @name, investors: @investors, kycs: @kycs, maker: @maker, approver: @approver,
                   quarters: @quarters, today: @today, say: method(:say))
  end

  def open_fund_one
    @opened = @quarters.first + 10.days
    @fund_one = book_for.open(name: "#{@name} Fund I", start: @opened, details: local("Growth equity in Indian mid-market companies"))
    lps.each { |folio_id, lp| commit_lp(folio_id, lp) unless lp[:close] }
  end

  def commit_lp(folio_id, lp, date: @opened)
    @fund_one.commit(folio_id, investor: @investors[lp[:name]], kyc: @kycs[lp[:name]], date:, close: lp[:close] || "First Close",
                               unit: lp[:unit] || "Class A", currency: lp[:foreign] ? market.foreign : market.currency, onboarded: lp[:kyc] != :draft,
                               amount_cents: lp[:foreign] ? market.foreign_commitment_cents : lp[:crores] * @cr)
  end

  # [date, what happens], in any order; #build plays them by date
  def story
    q = @quarters
    closes = ["First Close", "Second Close"]
    [
      *calls_and_folios(q, closes), *purchases(q), *exits(q), *running_costs(q), *@credit&.events,
      [q[9] + 20.days, -> { open_fund_two(q[9] + 20.days) }],
      *q.drop(1).map { |quarter_end| [quarter_end, -> { close_books(quarter_end) }] },
      # After the last close: what is on the team's desk this week
      [@today, -> { open_items(closes) }], [@today, -> { @credit&.open_items }]
    ]
  end

  def close_books(quarter_end)
    @fund_one.close_quarter(quarter_end)
    @fund_two&.close_quarter(quarter_end)
    @credit&.close_quarter(quarter_end)
    keep_accounts(quarter_end)
  end

  # The ledger and statements of both funds, one quarter behind the closes above. Fund I moved to the ledger at the start of a financial
  # year, with its history carried in as an opening balance; Fund II has used it since its first day.
  def keep_accounts(quarter_end)
    newest = quarter_end == @quarters.last
    @ledger_one&.close_quarter(quarter_end, latest: newest, issues: newest)
    @ledger_one ||= ledger_for(@fund_one).start(quarter_end + 1.day) if quarter_end == ledger_eve
    return unless @fund_two

    @ledger_two ||= ledger_for(@fund_two, entries: ["Legal and Professional Fees"]).start(LedgerBook.year_start(@fund_two.fund.start_date, market.year_start_month))
    @ledger_two.close_quarter(quarter_end, latest: newest)
  end

  # The last day of the financial year (31 March in India) with four to seven finished quarters after it: at least a full year of statements, and a year of history before
  def ledger_eve = @quarters[-8..-5].find { |quarter_end| quarter_end.next_day.month == market.year_start_month }

  def ledger_for(book, **) = LedgerBook.new(book:, maker: @maker, approver: @approver, say: method(:say), **)

  def calls_and_folios(quarters, closes)
    q = quarters
    call_one = nil
    [[q[0] + 15.days, lambda {
      call_one = @fund_one.call("Call 1 — Initial drawdown", pct: 24, call_date: q[0] + 15.days, due_date: q[0] + 30.days, closes:)
      @fund_one.settle(call_one)
    }],
     # Second close: the app raises Silverline's catch-up on Call 1, paid 50 days after everyone else
     [q[1] + 5.days, lambda {
       commit_lp("BR1-010", lps["BR1-010"], date: q[1] + 5.days)
       @fund_one.settle(call_one, "BR1-010" => { days: (q[1] + 25.days - call_one.due_date).to_i })
     }],
     [q[1] + 8.days, -> { call(2, "Retail and lending deals", 18, q[1] + 8.days, closes) }],
     [q[3] + 2.days, -> { call(3, "Tandoor and Aster Labs", 12, q[3] + 2.days, closes, { "BR1-009" => { pay: 1.02 } }) }],
     [q[4] + 30.days, lambda {
       @fund_one.adjust("BR1-006", amount_cents: 2 * @cr, as_of: q[4] + 30.days, type: "Top Up", reason: "Investor raised commitment after the first-year results")
     }],
     [q[5] + 2.days, lambda {
       call(4, "CareFirst and follow-ons", 11, q[5] + 2.days, closes, { "BR1-005" => { pay: 0 }, "BR1-007" => { pay: 0.6 } }, excluded: ["BR1-003"])
     }],
     # The secondary. The buyer's folio opens at zero with its own close, so no call touches it before the units move across.
     [q[7] + 12.days, lambda {
       @fund_one.commit("BR1-011", investor: @investors[secondary_buyer[:name]], kyc: @kycs[secondary_buyer[:name]], amount_cents: 0, date: @opened,
                                   close: "Secondary", onboarded: false)
       @fund_one.issue_units
       @fund_one.transfer("BR1-009", "BR1-011", ratio: 50, date: q[7] + 12.days)
     }]]
  end

  def call(number, purpose, pct, date, closes, outcomes = {}, excluded: [])
    made = @fund_one.call("Call #{number} — #{local(purpose)}", pct:, call_date: date, due_date: date + 15.days, closes:, excluded:)
    @fund_one.settle(made, outcomes)
  end

  def purchases(quarters)
    q = quarters
    home = market.units
    abroad = market.foreign_units
    # A winner re-rates: its price runs ahead of the profile's by this much a year since the purchase
    re_rating = ->(bought_on, a_year) { ->(date, price) { price * (1 + (a_year * (date - bought_on).to_f / 365)) } }
    # SkillSprout: cut hard at the valuation before the last one, then worthless. By valuation date, not by quarter: companies are
    # valued in March and September in India, June and December elsewhere, so the last one is not always in the newest quarter.
    marked_down, worthless = PortcoDemo.half_year_ends(@today, home).last(2)
    write_off = lambda do |date, price|
      next 0 if date >= worthless

      date >= marked_down ? price * 0.35 : price
    end
    # profile (PortcoDemo::PROFILES), bought on, stake, currency, options that bend the story
    [[1, q[0] + 40.days, 0.08, home, { reprice: re_rating.call(q[0] + 40.days, 0.25) }],
     [5, q[0] + 65.days, 0.07, home, {}],
     [4, q[1] + 30.days, 0.08, home, {}],
     [7, q[1] + 45.days, 0.06, home, { reprice: write_off }],
     [3, q[1] + 75.days, 0.05, home, { last_priced: q[7] }],
     [2, q[3] + 25.days, 0.07, home, {}],
     [0, q[3] + 50.days, 0.12, abroad, { reprice: re_rating.call(q[3] + 50.days, 0.2) }],
     [6, q[5] + 25.days, 0.07, home, { reprice: re_rating.call(q[5] + 25.days, 0.2) }]].map do |index, date, stake, units, options|
      [date, -> { buy_company(PortfolioCompany.new(profile_index: index, units:, today: @today, bought_on: date, stake:, **options)) }]
    end + [
      [q[5] + 30.days, -> { follow_on(q[5] + 30.days) }],
      # Both in one quarter: a conversion takes the note's cost away for earlier dates too, so a quarter that had already been
      # locked with the note in it would no longer match its own statements (continuity check)
      [q[10] + 5.days, -> { bridge_note(q[10] + 5.days) }],
      [q[10] + 65.days, -> { convert_bridge(q[10] + 65.days) }]
    ]
  end

  # The company, its whole KPI history, prices and PDFs, and the fund's purchase. The instrument is made first because a purchase
  # would otherwise create it in the fund's currency, and Aster Labs is priced in another one.
  def buy_company(company)
    pc = EvergreenDemoPortfolio.portfolio_company(@entity, company.name)
    InvestmentInstrument.find_or_create_by!(entity: @entity, portfolio_company: pc, name: "#{company.name} Equity") do |i|
      i.assign_attributes(category: "Unlisted", sub_category: "Equity", sector: company.industry, currency: company.units.currency,
                          investment_domicile: company.units.currency == market.currency ? "Domestic" : "Overseas")
    end
    PortcoDemo::Seeder.new(entity: @entity, user: @maker, fund: @fund_one.fund, execute: true, out: StringIO.new).seed_company(company)
    @companies[company.profile[:name][:inr]] = [pc, company]
    say("  Bought #{company.name} on #{company.investment_date}")
  end

  # Company record by the start of its Indian name ("Kirana"), whatever it is called in this market
  def pc(short_name) = @companies.find { |name, _| name.start_with?(short_name) }.last.first
  def equity(short_name) = InvestmentInstrument.find_by!(entity: @entity, portfolio_company: pc(short_name), name: "#{pc(short_name).investor_name} Equity")

  # The price on a date, from the valuations already recorded
  def price_on(short_name, date)
    Valuation.where(owner: pc(short_name), investment_instrument: equity(short_name), valuation_date: ..date).order(:valuation_date).last.per_share_value_cents
  end

  def buy_more(fund, short_name, shares, date, premium, notes)
    EvergreenDemoPortfolio.buy(fund, name: pc(short_name).investor_name, shares:, bought_on: date, cost_cents: (price_on(short_name, date) * premium * shares).round,
                                     sector: pc(short_name).sector, instrument_name: equity(short_name).name, notes: "#{notes} — #{NOTE}")
  end

  def follow_on(date) = buy_more(@fund_one.fund, "Kirana", 150_000, date, 1.04, "Follow-on round at a 4% step-up")

  # 3 crores of convertible notes (Rs 100 each)
  def bridge_note(date)
    EvergreenDemoPortfolio.buy(@fund_one.fund, name: pc("CareFirst").investor_name, shares: 300_000, bought_on: date, cost_cents: 3 * @cr,
                                               sector: pc("CareFirst").sector, instrument_name: local("CareFirst Bridge Note"), notes: "Bridge to the next round — #{NOTE}")
  end

  # The note becomes equity at a 20% discount to the current price, its usual reward for the early money
  def convert_bridge(date)
    note = @fund_one.fund.portfolio_investments.joins(:investment_instrument).find_by!(investment_instruments: { name: local("CareFirst Bridge Note") })
    to_quantity = (note.amount_cents / (price_on("CareFirst", date) * 0.8)).floor
    conversion = StockConversion.new(entity: @entity, fund: @fund_one.fund, from_portfolio_investment: note, from_instrument: note.investment_instrument,
                                     from_quantity: note.quantity, to_instrument: equity("CareFirst"), to_quantity:, conversion_date: date,
                                     notes: "Bridge note converted at a 20% discount — #{NOTE}")
    result = StockConverter.call(stock_conversion: conversion)
    raise "Bridge conversion: #{conversion.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?
  end

  def exits(quarters)
    q = quarters
    [[q[7] + 45.days, -> { exit_company("Sahaay", 0.4, q[7] + 45.days, 1.05, "Distribution 1 — Sahaay partial exit") }],
     [q[8] + 40.days, -> { exit_company("SwiftRoute", 1, q[8] + 40.days, 1.1, "Distribution 2 — SwiftRoute sale", unpaid: ["BR1-006"]) }]]
  end

  # Sells part or all of a holding, then pays the proceeds out 20 days later, keeping 10% of the gain back for claims by the buyer.
  # The cost of what was sold is the app's own attribution (first in, first out), read back from the sale.
  def exit_company(short_name, share, date, premium, title, unpaid: [])
    title = local(title)
    held = @fund_one.fund.portfolio_investments.where(investment_instrument: equity(short_name)).sum(:quantity)
    shares = (held * share).round
    sale = PortfolioInvestment.new(entity: @entity, fund: @fund_one.fund, portfolio_company: pc(short_name), investment_instrument: equity(short_name),
                                   investment_date: date, quantity: -shares, ex_expenses_base_amount_cents: (price_on(short_name, date) * premium * shares).round,
                                   category: "Unlisted", sub_category: "Equity", sector: pc(short_name).sector, notes: "#{title} — #{NOTE}",
                                   # Cost attribution runs now instead of in a delayed job
                                   created_by_import: true)
    result = WithValidationRules.skip { PortfolioInvestmentCreate.call(portfolio_investment: sale) }
    raise "Sale of #{short_name}: #{sale.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?

    cost = sale.reload.cost_of_sold_cents.abs
    raise "Sale of #{short_name}: the app attributed no cost to it" if cost.zero?

    @fund_one.distribute(title, date: date + 20.days, income_cents: ((sale.amount_cents - cost) * 0.9).round, cost_cents: cost.round, unpaid:)
  end

  # Supplier invoices every quarter, the yearly audit, one-off costs, and interest on idle cash
  def running_costs(quarters)
    quarters.drop(1).each_with_index.flat_map do |quarter_end, i|
      date = quarter_end - 10.days
      costs = { "Legal and Professional Fees" => 0.03 + (0.01 * (i % 3)), "Trustee Fees" => 0.015, "Custody and Fund Accounting" => 0.02 }
      costs["Audit Fees"] = 0.08 if quarter_end.month == 3
      costs["Fund Set-up Costs"] = 0.6 if i.zero?
      costs["Broken Deal Costs"] = 0.18 if i == 5
      [[date, lambda {
        costs.each { |name, crores| @fund_one.book(name, (crores * @cr).round, date:) }
        @fund_one.book("Interest on Fixed Deposits", (0.12 * @cr).round, date:, type: FundBook::RAW_INCOME)
        # What the late second-close investor owed for the time value of Call 1
        @fund_one.book("Equalisation Interest (Second Close)", (0.2 * @cr).round, date:, type: FundBook::RAW_INCOME) if i == 1
        @fund_two&.book("Legal and Professional Fees", (0.05 * @cr).round, date:)
      }]]
    end
  end

  # Fund II: one call, one new company before revenue, and a share of Kirana — which Fund I also owns
  def open_fund_two(date)
    @fund_two = book_for.open(name: "#{@name} Fund II", start: date, details: "Successor fund, first close")
    FUND_TWO.each do |folio_id, (name, crores)|
      @fund_two.commit(folio_id, investor: @investors[local(name)], kyc: @kycs[local(name)], amount_cents: crores * @cr, date:, unit: folio_id.end_with?("GP") ? "Class B" : "Class A")
    end
    @fund_two.settle(@fund_two.call("Call 1 — First close", pct: 8, call_date: date, due_date: date + 15.days, closes: ["First Close"]))
    buy_more(@fund_two.fund, "Kirana", 120_000, date + 30.days, 1.02, "Cross-fund round; advisory committee consent obtained")
    EvergreenDemoPortfolio.buy(@fund_two.fund, name: local("Meridian Robotics Pvt Ltd"), shares: 40_000, bought_on: date + 45.days, cost_cents: 6 * @cr,
                                               sector: "Deep Tech", notes: "Pre-revenue company — #{NOTE}")
  end

  # What is open this week: a call part-collected, a call and a payout waiting for approval
  def open_items(closes)
    closes += ["Secondary"]
    call_five = @fund_one.call("Call 5 — Fees and reserves", pct: 4, call_date: @today - 25.days, due_date: @today - 5.days, closes:)
    @fund_one.settle(call_five, "BR1-005" => { pay: 0 }, "BR1-004" => { verify: false }, "BR1-002" => { pay: 0, notice: false, verify: false })
    @fund_one.issue_units
    @fund_one.call("Call 6 — New platform deal", pct: 5, call_date: @today + 7.days, due_date: @today + 22.days, closes:, approve: false)
    @fund_one.distribute("Distribution 3 — Escrow release", date: @today + 10.days, income_cents: @cr, cost_cents: 0, approve: false)
  end

  # ---------- Around the funds ----------

  def after_the_story
    shape_kpis
    split_kirana
    # After the split, which rewrites the holdings the scenarios start from
    scenarios
    compliance
    side_letters
    desk_work
    deal_pipeline
  end

  # What-if scenarios on Fund I, starting from its last quarter close
  def scenarios
    @scenarios = ScenarioDesk.new(entity: @entity, market:, fund: @fund_one.fund, user: @maker, as_of: @quarters.last, today: @today,
                                  company: method(:pc), say: method(:say)).run
  end

  # From the start of the newest finished quarter. Fund II has not entered its costs, so its expense check says what is missing.
  def compliance
    @compliance = ComplianceDesk.new(entity: @entity, market:, owner: @analyst, approver: @approver, funds: [@fund_one.fund, @fund_two.fund],
                                     since: @quarters.last.beginning_of_quarter, today: @today, costs: { @fund_one.fund => @ledger_one.costs_this_year },
                                     say: method(:say)).run
  end

  def report(short_name, as_of, tag = "Actual") = KpiReport.find_by(entity: @entity, portfolio_company: pc(short_name), as_of:, tag_list: tag)

  # Turns clean KPI histories into what a fund really receives: budgets missed, a report missing, one never sent, one restated
  def shape_kpis
    q = @quarters
    { "Tandoor" => 1.22, "Kirana" => 0.97, "Sahaay" => 1.10 }.each { |company, factor| budget(company, factor) }
    # A gap in the middle of the history
    report("Urban", q[7]).destroy!
    # Sold in the quarter after q[8]: a company the fund no longer owns sends no more KPIs
    q.last(3).each { |as_of| report("SwiftRoute", as_of).destroy! }
    # The written-off company went silent: the last two quarters were asked for and never filled in
    q.last(2).each do |as_of|
      report("SkillSprout", as_of).destroy!
      KpiReport.create!(entity: @entity, user: @maker, portfolio_company: pc("SkillSprout"), as_of:, period: "Quarter", tag_list: "Actual", status: "link_sent",
                        enable_portco_upload: true, link_sent_at: as_of + 15.days)
    end
    # Submitted, not yet reviewed: kept out of every comparison until someone approves it
    latest = report("Sahaay", q.last)
    latest.update!(status: "submitted", submitted_at: 3.days.ago)
    latest.kpis.find_each(&:unapprove!)
    # Restated after the audit: the figure first reported stays on the row
    ebitda = report("CareFirst", q[9]).kpis.find_by!(name: "EBITDA")
    ebitda.update!(original_value: ebitda.value, value: (ebitda.value * 0.8).round, notes: "Restated after audit: lease costs moved above EBITDA")
    pre_revenue_kpis
    KpiPercentageChangeJob.perform_now(@entity.investors.portfolio_companies.ids, @maker.id)
  end

  # Budgets for the last four quarters, and red / amber / green against them: under 85% of budget is red, 95% and over is green
  def budget(short_name, factor)
    actuals = @quarters.last(4).filter_map { |as_of| report(short_name, as_of) }
    InvestorKpiMapping.where(entity: @entity, investor: pc(short_name), standard_kpi_name: %w[Revenue Contribution]).find_each do |mapping|
      mapping.update!(rag_direction: "higher_is_better", rag_comparator_tag: "Budget", rag_red_threshold: 0.85, rag_green_threshold: 0.95)
    end
    actuals.each do |actual|
      plan = KpiReport.create!(entity: @entity, user: @maker, portfolio_company: pc(short_name), as_of: actual.as_of, period: "Quarter", tag_list: "Budget", status: "reviewed")
      actual.kpis.where(name: %w[Revenue COGS Contribution EBITDA]).find_each do |kpi|
        # A budget never plans for the loss that happened: a negative actual is budgeted at break-even or better
        value = kpi.value.negative? ? kpi.value.abs * 0.2 : kpi.value * factor
        Kpi.create!(kpi_report: plan, entity: @entity, portfolio_company: pc(short_name), investor_kpi_mapping: kpi.investor_kpi_mapping, name: kpi.name, value: value.round)
      end
    end
  end

  # Meridian has no revenue yet: cash, burn and headcount instead of a profit and loss account
  def pre_revenue_kpis
    robotics = @entity.investors.find_by!(investor_name: local("Meridian Robotics Pvt Ltd"))
    here = ->(rupees) { market.cents(rupees) / 100 }
    rows = { "Revenue" => ["money", [0, 0]], "EBITDA" => ["money", [-6_500_000, -8_200_000].map(&here)], "Cash Balance" => ["money", [61_000_000, 52_800_000].map(&here)],
             "Employees" => ["numeric", [22, 27]] }
    mappings = rows.to_h do |name, (data_type, _)|
      [name, InvestorKpiMapping.create!(entity: @entity, investor: robotics, reported_kpi_name: name, standard_kpi_name: name, data_type:, category: "Early Stage",
                                        show_in_report: true, denomination: data_type == "money" ? market.units.denomination : nil)]
    end
    @quarters.last(2).each_with_index do |as_of, i|
      report = KpiReport.create!(entity: @entity, user: @maker, portfolio_company: robotics, as_of:, period: "Quarter", tag_list: "Actual", status: "reviewed")
      rows.each { |name, (_, values)| Kpi.create!(kpi_report: report, entity: @entity, portfolio_company: robotics, investor_kpi_mapping: mappings[name], name:, value: values[i]) }
    end
  end

  # 1 share becomes 5. Last, because it rewrites every recorded price and holding; what the holding is worth must not move.
  def split_kirana
    StockAdjustment.create!(entity: @entity, portfolio_company: pc("Kirana"), investment_instrument: equity("Kirana"), user: @maker, adjustment: 5,
                            category: "Unlisted", sub_category: "Equity", notes: "1:5 share split — #{NOTE}")
  end

  def side_letters
    { "BR1-001" => [
        ["reporting", "Quarterly portfolio report within 45 days of quarter end", "calendar_event", { frequency_rrule: "FREQ=QUARTERLY;BYMONTHDAY=15", next_due_date: (@today + 1.month).beginning_of_month + 14.days }, true],
        ["mfn", "Most favoured nation: offer any better fee term given to a smaller investor", "ongoing", { mfn_relevant: true }, true],
        ["notice", "Send the annual ESG statement", "one_time", { next_due_date: @today - 12.days }, true]
      ],
      "BR1-002" => [["fees", "Management fee reduced to 1.75% from the third year", "ongoing", {}, false]] }.each do |folio_id, obligations|
      commitment = @fund_one.folios.fetch(folio_id)
      document = Document.create!(entity: @entity, owner: commitment, user: @maker, name: "Side Letter", tag_list: "Side Letter", orignal: true,
                                  file: Rails.root.join(PortcoDemo::SIDE_LETTER[:file]).open)
      letter = SideLetter.create!(entity: @entity, capital_commitment: commitment, document:, executed_at: @opened, extraction_status: "manually_entered", notes: NOTE)
      obligations.each do |type, title, trigger, details, approve|
        obligation = SideLetterObligation.create!(entity: @entity, side_letter: letter, obligation_type: type, title:, trigger_type: trigger, owner_team: "ir",
                                                  owner_user: @analyst, source_clause: "Clause 4", **details)
        next unless approve

        result = ObligationApprove.call(obligation:, user: @approver)
        raise "Obligation #{title}: #{result[:error]}" unless result.success?
      end
    end
  end

  def desk_work
    fund = @fund_one.fund
    [["Chase Malhotra Holdings for Calls 4 and 5; default notice drafted by counsel", @today - 3.days, "IR", false],
     ["Match the unidentified receipt to Iyer Family Office and verify it", @today + 1.day, "Finance", false],
     ["Clear the AML name match for Coromandel Capital", @today + 2.days, "Compliance", false],
     ["Get an independent valuation of Urban Loom", @today - 30.days, "Portfolio Company", false],
     ["File the quarterly regulatory report", @quarters.last + 15.days, "Compliance", true]].each do |details, due_date, category, completed|
      Task.create!(entity: @entity, user: @maker, assigned_to: @analyst, owner: fund, details: local(details), due_date:, category:, completed:, tags: "demo")
    end
    [["BR1-005", "Spoke to the finance head: liquidity problem, asked for 60 more days. We have not agreed."],
     ["BR1-001", "Annual review went well. Wants more detail on the SkillSprout write-off."]].each do |folio_id, details|
      Note.create!(entity: @entity, user: @analyst, owner: @fund_one.folios.fetch(folio_id).investor, details: local(details), on: @today - 6.days, tags: "demo")
    end
    starts = (@today + 21.days).in_time_zone.change(hour: 11)
    Event.create!(entity: @entity, user: @maker, owner: fund, title: local("Advisory committee: cross-fund Kirana round"), start_time: starts, end_time: starts + 1.hour, source: "calendar")
  end

  # One closed deal and one open, with every part of each deal investor's panel filled in
  def deal_pipeline
    robotics = @entity.investors.find_by!(investor_name: local("Meridian Robotics Pvt Ltd"))
    bought_on = @fund_two.fund.portfolio_investments.where(portfolio_company: robotics).minimum(:investment_date)
    @deals = DealDesk.new(entity: @entity, market:, investors: @investors, maker: @maker, lead: @analyst, meridian_bought_on: bought_on, today: @today, say: method(:say)).run
  end

  # ---------- Output ----------

  def print_plan
    say("#{@execute ? 'EXECUTE' : 'DRY RUN'}: #{@name} (Investment Fund, #{market.currency}; one folio and one company in #{market.foreign})")
    say("  Every module on except: #{@left_off.map { |flag, why| "#{flag} (#{why})" }.join('; ')}")
    say("  AI on #{MODEL}: Jarvis, Support Assistant, all agents; Gemini key #{@gemini_key.present? ? 'found' : 'MISSING'}")
    say("  Fund I: #{LPS.size + 1} folios, #{@quarters.size - 1} quarters closed (#{@quarters[1]} .. #{@quarters.last}), 8 companies; Fund II: first close")
    say("  Fund I what-if scenarios: #{[ScenarioDesk::SENSITIVE, ScenarioDesk::STRESS, ScenarioDesk::FOLLOW_ON].map { |name| local(name) }.join('; ')}")
    say("  Deals: Project Monsoon (open, #{DealDesk::MONSOON.size} investors) and a closed co-investment (#{DealDesk::MERIDIAN.size} investors)")
    say("  Cap tables: every portfolio company of the equity funds, from its founding to the latest round")
    say("  Debt fund: #{@debt_fund ? "Credit Fund I, #{CreditDesk::LOANS.size} loans made and 2 being prepared" : 'no'}")
    say("  Open-ended fund: #{@open_fund ? 'yes' : 'no'}")
    say("  Document templates on Fund I and Fund II: #{[*TemplateDesk::TEMPLATES, *TemplateDesk::STATEMENTS].map(&:first).join(', ')}")
    say("  Document templates on the open-ended fund: #{[*TemplateDesk::TEMPLATES, *TemplateDesk::OPEN_FUND_STATEMENTS].map(&:first).join(', ')}") if @open_fund
    say("  Planted issues:")
    issues.each { |where, what| say("    #{where}: #{what}") }
  end

  def print_summary
    results = checks
    say("\nDone: #{@entity.name} — entity #{@entity.id}")
    [@fund_one, @fund_two, @credit&.book].compact.each { |book| say("  #{book.fund.name}: /funds/#{book.fund.id} — #{book.headline}") }
    say("  Loans: /funds/#{@credit.fund.id}?tab=loans-tab") if @credit
    say("  Statements: /financial_statements?fund_id=#{@fund_one.fund.id}   Ledger: /fund_ledger_setting?fund_id=#{@fund_one.fund.id}   Compliance: /compliance")
    say("  Scenarios: /fund_scenarios?fund_id=#{@fund_one.fund.id}")
    @deals.deals.each { |deal| say("  Deal #{deal.name}: /deals/#{deal.id}") }
    say("  Cap table: /investments?portfolio_company_id=#{pc('Kirana').id}&show_captable=true")
    say("  Log in as #{[@maker, @approver, @analyst].map(&:email).join(', ')}")
    say("  Checks:")
    print_checks(results)
  end

  def print_checks(results)
    results.each { |what, ok| say("    #{ok ? 'ok  ' : 'FAIL'} #{what}") }
    failed = results.reject(&:last)
    # A demo whose numbers do not tie is worse than none: end with an error, so nobody presents it by mistake
    raise "#{failed.size} check(s) failed: #{failed.map(&:first).join('; ')}" if failed.any?
  end
end

# Loaded last: they are DemoEntity classes themselves
require_relative "demo_entity/debt_fund_only"
require_relative "demo_entity/advisor_desk"
require_relative "demo_entity/cap_tables"
