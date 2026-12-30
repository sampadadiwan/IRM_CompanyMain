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

  attr_reader :entity, :fund_one, :fund_two, :credit, :market, :setup

  delegate :local, to: :market

  # currency: the firm's and its funds' main currency (Market::CURRENCIES).
  # gemini_key: overrides the app's own key (Rails credentials). open_fund: also build the open-ended fund; debt_fund: the credit fund. spvs: the US SPVs.
  # setup: whose story is told, see Setup
  def initialize(name: DEFAULT_NAME, currency: "INR", setup: nil, execute: false, gemini_key: nil, open_fund: true, debt_fund: true, spvs: true, passkey_sudo: false, password: "password", out: $stdout)
    @name = name
    @setup = Setup.fetch(setup)
    @market = Market.new(@setup[:currency] || currency, names: @setup[:names], foreign: @setup[:foreign])
    @cr = @market.unit_cents
    @execute = execute
    # CapHive's own Gemini key is where LlmService falls back to; it is copied to the firm because Jarvis reads the FIRM's key only
    @gemini_key = gemini_key.presence || Rails.application.credentials["GOOGLE_GEMINI_API_KEY"]
    @open_fund = open_fund
    @debt_fund = debt_fund
    # Not in the other stories: Jarvis's right answers for those firms (how many funds, how much committed) are written without SPVs
    @build_spvs = spvs && @setup.standard?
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
      us_spvs if @build_spvs
      # Last: the open-ended fund has templates too
      custom_notifications
      advisors if setup[:advisors]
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

  # Demo investors and payments must not reach a real outside system. A simulated connection talks to a mock, so it never stops a seed.
  # The reason, naming the connections to pause, or nil
  def self.live_connections_refusal(entity)
    live = IntegrationConnection.deliverable.where(entity_id: entity.id).order(:id).reject(&:simulated?)
    return if live.empty?

    names = live.map { |connection| "#{connection.provider_label} (#{connection.name})" }.to_sentence
    "Demo investors and payments could be sent to #{names}. Pause real connections under Integrations, then run this again"
  end

  # The planted real-world problems: [where to look, what is wrong]
  def issues
    return setup[:issues] if setup[:issues]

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
     *(@debt_fund ? credit_issues : []), *(@build_spvs ? SpvDesk::ISSUES : []),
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
     *(@spv_desk ? @spv_desk.checks : []).map { |what, ok| ["SPVs: #{what}", ok] },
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
    EvergreenDemoFund.new(entity: @entity, currency: market.currency, profile: market.open_fund_profile.merge(setup[:open_fund]), execute: true, out: @out).run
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

  # US SPVs, always in dollars, with their own investors
  def us_spvs
    @spv_desk = SpvDesk.new(entity: @entity, out: @out).tap(&:build_all)
  end

  # The people who bring investors to the funds and look after them
  def advisors
    AdvisorDesk.new(entity: @entity, execute: true, out: @out, **setup[:advisors]).run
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
  def lps = @lps ||= setup[:lps].transform_values { |lp| localised(lp) }
  def secondary_buyer = localised(setup[:secondary][:buyer])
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
    bank_code = market.tax_and_bank_code(digest).last
    kyc = InvestorKyc.new(entity: @entity, investor:, full_name: lp[:name], kyc_type: lp[:individual] ? "individual" : "non_individual",
                          residency: lp[:residency] || "domestic", submission_status: "not_sent", birth_date: Date.new(1980, 4, 12))
    # A form never sent has nothing filled in; a draft has the tax id and address but no bank details
    kyc.assign_attributes(**tax_number(lp, digest), address: "1 Demo Street, #{lp[:city]}", corr_address: "1 Demo Street, #{lp[:city]}", submission_status: "draft_saved") unless lp[:kyc] == :not_sent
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

  # The KYC's tax number, by its column
  def tax_number(_investor, digest) = { PAN: market.tax_and_bank_code(digest).first }

  # ---------- The story ----------

  def book_for = FundBook.new(entity: @entity, market:, maker: @maker, approver: @approver, say: method(:say))

  # The debt fund: its loans and their troubles are played in the same story, by date
  def credit_desk
    CreditDesk.new(book: book_for, entity: @entity, name: @name, investors: @investors, kycs: @kycs, maker: @maker, approver: @approver,
                   quarters: @quarters, today: @today, say: method(:say), changes: setup[:credit])
  end

  # What FundBook#open needs to know about a fund's terms
  def terms_of(fund) = setup[fund].slice(:classes, :hurdle, :fee_on, :catch_up)

  def open_fund_one
    @opened = @quarters.first + 10.days
    @fund_one = book_for.open(name: "#{@name} Fund I", start: @opened, details: local(setup[:about]), **terms_of(:fund_one))
    lps.each { |folio_id, lp| commit_lp(folio_id, lp) unless lp[:close] }
  end

  # The date of [quarter, days] or [:today, days], see Setup
  def on((from, days)) = (from == :today ? @today : @quarters[from]) + days.days

  def commit_lp(folio_id, lp, date: @opened)
    @fund_one.commit(folio_id, investor: @investors[lp[:name]], kyc: @kycs[lp[:name]], date:, close: lp[:close] || "First Close",
                               unit: lp[:unit] || "Class A", currency: lp[:foreign] ? market.foreign : market.currency, onboarded: lp[:kyc] != :draft,
                               amount_cents: lp[:foreign] ? market.foreign_commitment_cents : lp[:crores] * @cr)
  end

  # [date, what happens], in any order; #build plays them by date
  def story
    q = @quarters
    opens = on(setup[:fund_two][:opens])
    this_week, earlier = setup[:calls].partition { |plan| plan[:at].first == :today }
    [
      *calls_and_folios(earlier), *purchases, *exits, *running_costs(q), *@credit&.events,
      [opens, -> { open_fund_two(opens) }], *fund_two_calls,
      *q.drop(1).map { |quarter_end| [quarter_end, -> { close_books(quarter_end) }] },
      # After the last close: what is on the team's desk this week
      [@today, -> { open_items(this_week) }], [@today, -> { @credit&.open_items }]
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
    @ledger_one&.close_quarter(quarter_end, latest: newest, issues: newest && setup[:ledger_issues])
    @ledger_one ||= ledger_for(@fund_one).start(quarter_end + 1.day) if quarter_end == ledger_eve
    return unless @fund_two

    @ledger_two ||= ledger_for(@fund_two, entries: ["Legal and Professional Fees"]).start(LedgerBook.year_start(@fund_two.fund.start_date, market.year_start_month))
    @ledger_two.close_quarter(quarter_end, latest: newest)
  end

  # The last day of the financial year (31 March in India) with four to seven finished quarters after it: at least a full year of statements, and a year of history before
  def ledger_eve = @quarters[-8..-5].find { |quarter_end| quarter_end.next_day.month == market.year_start_month }

  def ledger_for(book, **) = LedgerBook.new(book:, maker: @maker, approver: @approver, say: method(:say), **)

  def calls_and_folios(plans)
    late = setup[:late_close]
    secondary = setup[:secondary]
    [*plans.map { |plan| [on(plan[:at]), -> { call(plan) }] },
     # Second close: the app raises the late investor's catch-up on Call 1, paid weeks after everyone else
     [on(late[:at]), lambda {
       commit_lp(late[:folio], lps.fetch(late[:folio]), date: on(late[:at]))
       @fund_one.settle(@call_one, late[:folio] => { days: (on(late[:at]) + late[:paid_after].days - @call_one.due_date).to_i })
     }],
     *setup[:top_ups].map do |change|
       [on(change[:at]), lambda {
         @fund_one.adjust(change[:folio], amount_cents: (change[:crores] * @cr).round, as_of: on(change[:at]), type: change[:type] || "Top Up", reason: change[:reason])
       }]
     end,
     # The secondary. The buyer's folio opens at zero with its own close, so no call touches it before the units move across.
     [on(secondary[:at]), lambda {
       @fund_one.commit(secondary[:folio], investor: @investors[secondary_buyer[:name]], kyc: @kycs[secondary_buyer[:name]], amount_cents: 0, date: @opened,
                                           close: "Secondary", unit: secondary[:unit] || "Class A", onboarded: secondary_buyer[:kyc] == :verified)
       @fund_one.issue_units
       @fund_one.transfer(secondary[:from], secondary[:folio], ratio: secondary[:ratio], date: on(secondary[:at]))
     }]]
  end

  # One capital call of Fund I, and what each investor did about it
  def call(plan)
    date = on(plan[:at])
    # The folio bought in the secondary has a close of its own: it is called only once it holds units
    closes = ["First Close", "Second Close", *("Secondary" if plan[:secondary])]
    made = @fund_one.call("Call #{plan[:number]} — #{local(plan[:purpose])}", pct: plan[:pct], call_date: date, due_date: date + (plan[:days_to_pay] || 15).days, closes:,
                                                                             excluded: plan[:excluded] || [], approve: plan.fetch(:approve, true))
    @call_one = made if plan[:number] == 1
    @fund_one.settle(made, plan[:outcomes] || {}) if plan.fetch(:approve, true)
  end

  def purchases
    [*setup[:purchases].map { |plan| [on(plan[:at]), -> { buy_company(bought_company(plan)) }] },
     *setup[:follow_ons].map { |plan| [on(plan[:at]), -> { buy_more(@fund_one.fund, plan[:company], plan[:shares], on(plan[:at]), plan[:premium], plan[:notes]) }] },
     # Both in one quarter: a conversion takes the note's cost away for earlier dates too, so a quarter that had already been
     # locked with the note in it would no longer match its own statements (continuity check)
     *(bridge = setup[:bridge]) && [[on(bridge[:at]), -> { bridge_note(on(bridge[:at])) }], [on(bridge[:converted]), -> { convert_bridge(on(bridge[:converted])) }]]]
  end

  def bought_company(plan)
    bought_on = on(plan[:at])
    reprice = if plan[:written_off] then write_off_prices
              elsif plan[:rerate]
                # A winner re-rates: its price runs ahead of the profile's by this much a year since the purchase
                ->(date, price) { price * (1 + (plan[:rerate] * (date - bought_on).to_f / 365)) }
              end
    PortfolioCompany.new(profile_index: plan[:profile], units: plan[:foreign] ? market.foreign_units : market.units, today: @today, bought_on:, stake: plan[:stake], reprice:,
                         last_priced: plan[:last_priced] && @quarters[plan[:last_priced]], changes: plan[:kpis] || {}, seed: setup[:kpi_seed])
  end

  # Cut hard at the valuation before the last one, then worthless. By valuation date, not by quarter: companies are
  # valued in March and September in India, June and December elsewhere, so the last one is not always in the newest quarter.
  def write_off_prices
    marked_down, worthless = PortcoDemo.half_year_ends(@today, market.units).last(2)
    lambda do |date, price|
      next 0 if date >= worthless

      date >= marked_down ? price * 0.35 : price
    end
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

  # Convertible notes (Rs 100 each)
  def bridge_note(date)
    company = pc(setup[:bridge][:company])
    EvergreenDemoPortfolio.buy(@fund_one.fund, name: company.investor_name, shares: setup[:bridge][:notes], bought_on: date, cost_cents: setup[:bridge][:crores] * @cr,
                                               sector: company.sector, instrument_name: bridge_name, notes: "Bridge to the next round — #{NOTE}")
  end

  def bridge_name = local("#{setup[:bridge][:company]} Bridge Note")

  # The note becomes equity at a discount to the current price, its usual reward for the early money
  def convert_bridge(date)
    company, discount = setup[:bridge].values_at(:company, :discount)
    note = @fund_one.fund.portfolio_investments.joins(:investment_instrument).find_by!(investment_instruments: { name: bridge_name })
    to_quantity = (note.amount_cents / (price_on(company, date) * (1 - discount))).floor
    conversion = StockConversion.new(entity: @entity, fund: @fund_one.fund, from_portfolio_investment: note, from_instrument: note.investment_instrument,
                                     from_quantity: note.quantity, to_instrument: equity(company), to_quantity:, conversion_date: date,
                                     notes: "Bridge note converted at a #{(discount * 100).round}% discount — #{NOTE}")
    result = StockConverter.call(stock_conversion: conversion)
    raise "Bridge conversion: #{conversion.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?
  end

  def exits
    setup[:exits].map { |plan| [on(plan[:at]), -> { exit_company(plan[:company], plan[:share], on(plan[:at]), plan[:premium], plan[:title], unpaid: plan[:unpaid] || []) }] }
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
      rates = setup[:costs]
      costs = { "Legal and Professional Fees" => rates[:legal] + (0.01 * (i % 3)), "Trustee Fees" => rates[:trustee], "Custody and Fund Accounting" => rates[:custody] }
      costs["Audit Fees"] = rates[:audit] if quarter_end.month == 3
      costs["Fund Set-up Costs"] = rates[:set_up] if i.zero?
      costs["Broken Deal Costs"] = rates[:broken_deal] if i == 5 && rates[:broken_deal]
      [[date, lambda {
        costs.each { |name, crores| @fund_one.book(name, (crores * @cr).round, date:) }
        @fund_one.book("Interest on Fixed Deposits", (rates[:interest] * @cr).round, date:, type: FundBook::RAW_INCOME)
        # What the late second-close investor owed for the time value of Call 1
        @fund_one.book("Equalisation Interest (Second Close)", (rates[:equalisation] * @cr).round, date:, type: FundBook::RAW_INCOME) if i == 1
        @fund_two&.book("Legal and Professional Fees", (setup[:fund_two][:costs] * @cr).round, date:)
      }]]
    end
  end

  # Fund II: its first call, one new company before revenue, and shares Fund I's companies sell — a company both funds then own
  def open_fund_two(date)
    plan = setup[:fund_two]
    @fund_two = book_for.open(name: "#{@name} Fund II", start: date, details: "Successor fund, first close", **terms_of(:fund_two))
    plan[:folios].each do |folio_id, (name, crores, unit)|
      @fund_two.commit(folio_id, investor: @investors[local(name)], kyc: @kycs[local(name)], amount_cents: crores * @cr, date:, unit: unit || (folio_id.end_with?("GP") ? "Class B" : "Class A"))
    end
    @fund_two.settle(@fund_two.call("Call 1 — First close", pct: plan[:call], call_date: date, due_date: date + 15.days, closes: ["First Close"]), plan[:outcomes])
    plan[:buys].each { |buy| buy_more(@fund_two.fund, buy[:company], buy[:shares], date + buy[:after].days, buy[:premium], buy[:notes]) }
    robotics = plan[:meridian]
    EvergreenDemoPortfolio.buy(@fund_two.fund, name: local("Meridian Robotics Pvt Ltd"), shares: robotics[:shares], bought_on: date + robotics[:after].days, cost_cents: robotics[:crores] * @cr,
                                               sector: "Deep Tech", notes: "Pre-revenue company — #{NOTE}")
  end

  # Later calls of Fund II, when the setup has any
  def fund_two_calls
    setup[:fund_two][:more_calls].map do |plan|
      date = on(plan[:at])
      [date, lambda {
        made = @fund_two.call("Call #{plan[:number]} — #{local(plan[:purpose])}", pct: plan[:pct], call_date: date, due_date: date + 15.days, closes: ["First Close"], approve: plan.fetch(:approve, true))
        @fund_two.settle(made, plan[:outcomes] || {}) if plan.fetch(:approve, true)
      }]
    end
  end

  # What is open this week: calls part-collected or waiting for approval, and the newest payout
  def open_items(calls)
    calls.each do |plan|
      call(plan)
      @fund_one.issue_units
    end
    payout = setup[:last_payout]
    @fund_one.distribute(payout[:title], date: @today + payout[:in_days], income_cents: (payout[:crores] * @cr).round, cost_cents: 0, approve: payout[:approve], unpaid: payout[:unpaid] || [])
  end

  # ---------- Around the funds ----------

  def after_the_story
    shape_kpis
    split_shares if setup[:split]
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
                                  company: method(:pc), plans: setup[:scenarios], say: method(:say)).run
  end

  # From the start of the newest finished quarter. Fund II has not entered its costs, so its expense check says what is missing.
  def compliance
    @compliance = ComplianceDesk.new(entity: @entity, market:, owner: @analyst, approver: @approver, funds: [@fund_one.fund, @fund_two.fund],
                                     since: @quarters.last.beginning_of_quarter, today: @today, costs: setup[:compliance][:costs_entered] ? { @fund_one.fund => @ledger_one.costs_this_year } : {},
                                     plan: setup[:compliance], say: method(:say)).run
  end

  def report(short_name, as_of, tag = "Actual") = KpiReport.find_by(entity: @entity, portfolio_company: pc(short_name), as_of:, tag_list: tag)

  # Turns clean KPI histories into what a fund really receives: budgets missed, a report missing, one never sent, one restated
  def shape_kpis
    q = @quarters
    plan = setup[:kpis]
    plan[:budgets].each { |company, factor| budget(company, factor) }
    # A gap in the middle of the history
    plan[:missing].each { |company, quarter| report(company, q[quarter]).destroy! }
    # A company the fund no longer owns sends no more KPIs
    setup[:exits].select { |sale| sale[:share] == 1 }.each do |sale|
      q.select { |as_of| as_of > on(sale[:at]) }.each { |as_of| report(sale[:company], as_of).destroy! }
    end
    # Silent companies: the last two quarters were asked for and never filled in
    plan[:silent].product(q.last(2)).each do |company, as_of|
      report(company, as_of).destroy!
      KpiReport.create!(entity: @entity, user: @maker, portfolio_company: pc(company), as_of:, period: "Quarter", tag_list: "Actual", status: "link_sent",
                        enable_portco_upload: true, link_sent_at: as_of + 15.days)
    end
    # Submitted, not yet reviewed: kept out of every comparison until someone approves it
    plan[:waiting].each do |company|
      latest = report(company, q.last)
      latest.update!(status: "submitted", submitted_at: 3.days.ago)
      latest.kpis.find_each(&:unapprove!)
    end
    # Restated after the audit: the figure first reported stays on the row
    if plan[:restated]
      company, quarter, factor = plan[:restated]
      ebitda = report(company, q[quarter]).kpis.find_by!(name: "EBITDA")
      ebitda.update!(original_value: ebitda.value, value: (ebitda.value * factor).round, notes: "Restated after audit: lease costs moved above EBITDA")
    end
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

  # 1 share becomes several. Last, because it rewrites every recorded price and holding; what the holding is worth must not move.
  def split_shares
    company, into = setup[:split].values_at(:company, :into)
    StockAdjustment.create!(entity: @entity, portfolio_company: pc(company), investment_instrument: equity(company), user: @maker, adjustment: into,
                            category: "Unlisted", sub_category: "Equity", notes: "1:#{into} share split — #{NOTE}")
  end

  def side_letters
    setup[:side_letters].each do |folio_id, obligations|
      commitment = @fund_one.folios.fetch(folio_id)
      document = Document.create!(entity: @entity, owner: commitment, user: @maker, name: "Side Letter", tag_list: "Side Letter", orignal: true,
                                  file: Rails.root.join(PortcoDemo::SIDE_LETTER[:file]).open)
      letter = SideLetter.create!(entity: @entity, capital_commitment: commitment, document:, executed_at: @opened, extraction_status: "manually_entered", notes: NOTE)
      obligations.each do |type, title, trigger, plan, approve|
        details = plan.except(:quarterly, :due_in)
        details[:next_due_date] = @today + plan[:due_in] if plan[:due_in]
        details.merge!(frequency_rrule: "FREQ=QUARTERLY;BYMONTHDAY=15", next_due_date: (@today + 1.month).beginning_of_month + 14.days) if plan[:quarterly]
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
    setup[:tasks].each do |details, due, category, completed|
      due_date = due == :last_quarter ? @quarters.last + 15.days : @today + due.days
      Task.create!(entity: @entity, user: @maker, assigned_to: @analyst, owner: fund, details: local(details), due_date:, category:, completed:, tags: "demo")
    end
    setup[:notes].each do |folio_id, days_ago, details|
      Note.create!(entity: @entity, user: @analyst, owner: @fund_one.folios.fetch(folio_id).investor, details: local(details), on: @today - days_ago.days, tags: "demo")
    end
    setup[:meetings].each do |title, in_days|
      starts = (@today + in_days.days).in_time_zone.change(hour: 11)
      Event.create!(entity: @entity, user: @maker, owner: fund, title: local(title), start_time: starts, end_time: starts + 1.hour, source: "calendar")
    end
  end

  # One closed deal and one open, with every part of each deal investor's panel filled in
  def deal_pipeline
    robotics = @entity.investors.find_by!(investor_name: local("Meridian Robotics Pvt Ltd"))
    bought_on = @fund_two.fund.portfolio_investments.where(portfolio_company: robotics).minimum(:investment_date)
    @deals = DealDesk.new(entity: @entity, market:, investors: @investors, maker: @maker, lead: @analyst, meridian_bought_on: bought_on, today: @today, say: method(:say), plan: setup[:deals]).run
  end

  # ---------- Output ----------

  def print_plan
    say("#{@execute ? 'EXECUTE' : 'DRY RUN'}: #{@name} (Investment Fund, #{market.currency}; one folio and one company in #{market.foreign})")
    say("  Every module on except: #{@left_off.map { |flag, why| "#{flag} (#{why})" }.join('; ')}")
    say("  AI on #{MODEL}: Jarvis, Support Assistant, all agents; Gemini key #{@gemini_key.present? ? 'found' : 'MISSING'}")
    say("  Fund I: #{setup[:lps].size + 1} folios, #{@quarters.size - 1} quarters closed (#{@quarters[1]} .. #{@quarters.last}), #{setup[:purchases].size} companies; Fund II: first close")
    say("  Fund I what-if scenarios: #{ScenarioDesk.names(setup[:scenarios]).values.map { |name| local(name) }.join('; ')}")
    say("  Deals: Project Monsoon (open, #{DealDesk::MONSOON.size} investors) and a closed co-investment (#{DealDesk::MERIDIAN.size} investors)")
    say("  Cap tables: every portfolio company of the equity funds, from its founding to the latest round")
    say("  Debt fund: #{@debt_fund ? "Credit Fund I, #{(setup[:credit][:loans] || CreditDesk::LOANS).size} loans made and 2 being prepared" : 'no'}")
    say("  Open-ended fund: #{@open_fund ? 'yes' : 'no'}")
    say("  SPVs (US, in dollars): #{@build_spvs ? SpvDesk.summary : 'no'}")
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
    say("  SPVs: /spvs   SPV templates: /spv_templates   Ready to convert: #{@spv_desk.ready_path}") if @spv_desk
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

# Loaded last: they are DemoEntity classes themselves, or use its constants
require_relative "demo_entity/setup"
require_relative "demo_entity/debt_fund_only"
require_relative "demo_entity/advisor_desk"
require_relative "demo_entity/cap_tables"
require_relative "demo_entity/spv_compliance"
require_relative "demo_entity/spv_desk"
