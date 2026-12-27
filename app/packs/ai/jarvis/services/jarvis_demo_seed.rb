# frozen_string_literal: true

# `rake jarvis:seed_demo` (task 5.1, C1): the made-up firm the 30-question spike run is asked about. Demo Capital with Fund II and
# Fund III, 20 Indian investors with commitments, Call 4 on Fund II (7 investors late, the rest paid) and Call 5 on Fund III, and the
# users Meera (GP, asks the questions) and Arjun (firm admin). Safe to run twice: everything is found by name before it is created, and an existing user's password is never touched.
# Users get a random password per run, printed once by the rake task and stored nowhere else (the seed is meant for staging).
#
# Refuses in production (X18) and on the copy of production data (port 33066 / the "restored" host), so it can never put a made-up
# firm among real ones. The Gemini key is NOT set here: the firm admin adds it in Entity Settings, as a real firm would.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (Phase 5 build decisions)
class JarvisDemoSeed
  FIRM = "Demo Capital"
  PROD_COPY_PORT = 33_066

  class Refused < StandardError; end

  # name => committed rupees to Fund II (the question set in jarvis_spike_questions.yml is written against these)
  COMMITMENTS = {
    "Anil Kulkarni" => 55_000_000, "Bhavna Shah" => 42_500_000, "Chetan Rao" => 31_000_000, "Deepa Menon" => 27_500_000,
    "Esha Kapoor" => 20_000_000, "Farhan Sheikh" => 19_000_000, "Gita Nair" => 15_000_000, "Harish Iyer" => 12_500_000,
    "Indira Reddy" => 9_000_000, "Jayant Joshi" => 7_500_000, "Kavita Desai" => 6_000_000, "Lakshmi Pillai" => 5_250_000,
    "Manoj Verma" => 4_000_000, "Neha Gupta" => 3_500_000, "Om Prakash Singh" => 3_000_000, "Pooja Mehta" => 2_500_000,
    "Rajesh Khanna" => 2_000_000, "Sunita Bhatia" => 1_500_000, "Tarun Malhotra" => 1_000_000, "Uma Chaudhary" => 800_000
  }.freeze
  # The first seven are late on Call 4 (the "who is late" example); amounts due in rupees
  LATE_ON_CALL_4 = ["Anil Kulkarni", 11_000_000, "Bhavna Shah", 8_500_000, "Chetan Rao", 6_200_000, "Deepa Menon", 5_500_000,
                    "Esha Kapoor", 4_000_000, "Farhan Sheikh", 3_800_000, "Gita Nair", 3_000_000].each_slice(2).to_h.freeze
  FUND_III = ["Anil Kulkarni", "Bhavna Shah", "Harish Iyer", "Indira Reddy", "Jayant Joshi", "Kavita Desai", "Manoj Verma", "Neha Gupta"].freeze

  # Console demo (add-jarvis-console business-rules › Shared setup): three portfolio companies with quarterly actuals, as_of
  # 31/12/2025, 31/03/2026, 30/06/2026, 30/09/2026. EBITDA exists only for the two middle quarters (the comparison example).
  QUARTERS = [Date.new(2025, 12, 31), Date.new(2026, 3, 31), Date.new(2026, 6, 30), Date.new(2026, 9, 30)].freeze
  PORTFOLIO_KPIS = {
    "Saffron Foods" => { "Revenue" => [39.0, 42.0, 47.5, 51.0], "EBITDA" => [nil, 6.0, 7.2, nil] },
    "Kestrel Labs" => { "Revenue" => [19.0, 18.2, 16.9, 17.4], "EBITDA" => [nil, -1.0, -0.6, nil] },
    "Nilgiri Health" => { "Revenue" => [8.1, 9.4, 12.1, 13.0], "EBITDA" => [nil, 0.8, 1.5, nil] }
  }.freeze
  # Investors whose names the name resolver is asked about (Bhavna Shah and Anil Kulkarni are already commitments above)
  EXTRA_INVESTORS = ["Arora Family Trust", "Arora Holdings", "Mehta & Sons", "Iyer Ventures", "Kotak Family Office", "Nair Trust"].freeze

  class << self
    # @return [String] "Demo Capital ready", followed by the one-time password when the run created the demo users
    # @raise [Refused]
    def call
      refuse_unless_safe!
      password = new.seed
      return "#{FIRM} ready" unless password

      "#{FIRM} ready (password for the new demo users, shown once: #{password})"
    end

    # X18 — never in production, never on the production-data copy
    def refuse_unless_safe!
      raise Refused, "refusing to seed in production" if Rails.env.production?

      config = ActiveRecord::Base.connection_db_config.configuration_hash
      return unless config[:port].to_i == PROD_COPY_PORT || config[:host].to_s.include?("restored")

      raise Refused, "refusing to seed the production-data copy (port #{PROD_COPY_PORT})"
    end
  end

  # @return [String, nil] the random password given to demo users created in this run; nil when none were created
  def seed
    @password = SecureRandom.alphanumeric(24)
    @created_users = false
    ActiveRecord::Base.transaction do
      @entity = firm
      @fund2 = fund("Fund II")
      @fund3 = fund("Fund III")
      users
      @folios = COMMITMENTS.to_h { |name, amount| [name, folio(name, amount)] }
      call4 = capital_call(@fund2, "Call 4")
      call5 = capital_call(@fund3, "Call 5")
      # Only an approved call can be late: on a draft nobody has been asked for the money yet
      [call4, call5].each { |call| call.update_columns(approved: true) }
      COMMITMENTS.each_key { |name| remit(call4, @folios.fetch(name), LATE_ON_CALL_4[name]) }
      FUND_III.each { |name| remit(call5, fund3_folio(name), 500_000) }
      EXTRA_INVESTORS.each { |name| investor(name) }
      PORTFOLIO_KPIS.each { |company, kpis| portfolio_company_kpis(company, kpis) }
      briefing_demo
    end
    @created_users ? @password : nil
  end

  # ---- Gold-set scenarios (add-jarvis-slow-brain task 1.3) ----------------------------------------------------------------------------
  # The records one gold item's question is about (business-rules › Shared setup). Each builder finds before it creates, so running a
  # scenario twice leaves one copy. `demo_base` needs nothing beyond #seed.
  SCENARIO_BUILDERS = {
    "demo_base" => nil, "kotak_side_letter_fee" => :scenario_kotak, "nair_no_contact" => :scenario_nair, "arora_unverified_payment" => :scenario_arora,
    "arora_balance" => :scenario_arora, "iyer_bounce" => :scenario_iyer, "call5_unapproved" => :scenario_call5, "mehta_call" => :scenario_mehta,
    "call6_unapproved" => :scenario_call6, "fund_compliance" => :scenario_compliance
  }.freeze

  # @param key [String] one of SCENARIO_BUILDERS
  # @return [Boolean] true when the scenario's records exist now
  # @raise [KeyError] an unknown scenario
  def build_scenario(key)
    builder = SCENARIO_BUILDERS.fetch(key.to_s)
    self.class.refuse_unless_safe!
    ActiveRecord::Base.transaction do
      @password = SecureRandom.alphanumeric(24)
      @entity = firm
      @fund2 = fund("Fund II")
      @fund3 = fund("Fund III")
      users
      send(builder) if builder
    end
    # After the transaction: a compliance run opens its own snapshot, which MySQL refuses inside another one
    JarvisComplianceDemo.call(@entity, fund("Fund VII")) if key.to_s == "fund_compliance"
    true
  end

  private

  # add-jarvis-wow (briefing demo): Fund IX whose Call 1 fell due 16/12/2026 with Rs 50 lakh outstanding, Bhavna Shah's KYC that
  # expired 17/12/2026, and the firm's switches for overdue calls, expired KYCs and large payments (Rs 1 crore). Every piece is
  # found before it is created, so a second run leaves one copy. Documents stay off, as the business rules start the firm.
  def briefing_demo
    fund_ix = fund("Fund IX")
    call = capital_call(fund_ix, "Call 1")
    # The call's own totals are what the sweep compares (collected < called); the remittance below is the Rs 50 lakh still owed
    call.update_columns(due_date: Date.new(2026, 12, 16), call_amount_cents: 5_000_000 * 100, collected_amount_cents: 0, approved: true)
    remit(call, commitment(fund_ix, "Anil Kulkarni", COMMITMENTS.fetch("Anil Kulkarni")), 5_000_000)
    expired_kyc("Bhavna Shah", Date.new(2026, 12, 17))
    rule = JarvisHouseRule.find_by(entity_id: @entity.id) || JarvisHouseRule.new(JarvisHouseRule::DEFAULTS.merge(entity: @entity))
    rule.briefing_kinds = %w[call_overdue kyc_expired payment_large] if Array(rule.briefing_kinds).empty?
    rule.save!
  end

  def expired_kyc(name, expiry)
    investor = investor(name)
    kyc = InvestorKyc.find_by(entity_id: @entity.id, investor_id: investor.id, full_name: name) ||
          FactoryBot.build(:investor_kyc, entity: @entity, investor:, full_name: name).tap { |k| k.save!(validate: false) }
    kyc.update_columns(expiry_date: expiry) unless kyc.expiry_date == expiry
  end

  def firm
    entity = Entity.find_by(name: FIRM) || FactoryBot.create(:entity, name: FIRM, entity_type: "Investment Fund")
    entity.permissions.set(:enable_mcp)
    entity.permissions.set(:enable_jarvis)
    entity.save!(validate: false)
    setting = entity.entity_setting || entity.create_entity_setting!
    setting.update!(mcp_enabled: true, mcp_allowed_roles_list: %w[employee company_admin], jarvis_stage_allowed: true)
    entity
  end

  def fund(name)
    Fund.find_by(entity_id: @entity.id, name:) || FactoryBot.create(:fund, entity: @entity, name:, currency: "INR")
  end

  def users
    { "Meera" => ["Iyer", %w[company_admin employee]], "Arjun" => ["Mehta", %w[company_admin]] }.each do |first, (last, roles)|
      next if User.exists?(entity_id: @entity.id, first_name: first, last_name: last)

      user = FactoryBot.create(:user, entity: @entity, first_name: first, last_name: last, email: "#{first.downcase}@demo-capital.example",
                                      password: @password)
      @created_users = true
      roles.each { |role| user.add_role(role) }
    end
  end

  def investor(name)
    Investor.find_by(entity_id: @entity.id, investor_name: name) ||
      FactoryBot.create(:investor, entity: @entity, investor_name: name,
                                   investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"))
  end

  def portfolio_company(name)
    Investor.find_by(entity_id: @entity.id, investor_name: name, category: "Portfolio Company") ||
      FactoryBot.create(:investor, entity: @entity, investor_name: name, category: "Portfolio Company",
                                   investor_entity: FactoryBot.create(:entity, entity_type: "Company", name: "#{name} Pvt Ltd"))
  end

  # Quarterly actuals for one company; a nil is a quarter with no figure. Written without callbacks' checks (validate: false) like
  # the fund rows above, and only when missing, so a second run changes nothing.
  def portfolio_company_kpis(name, kpis)
    company = portfolio_company(name)
    user = User.find_by!(entity_id: @entity.id, first_name: "Meera")
    kpis.each do |kpi_name, values|
      QUARTERS.zip(values).each do |as_of, value|
        next if value.nil?

        report = KpiReport.find_by(entity_id: @entity.id, portfolio_company_id: company.id, period: "quarter", as_of:, tag_list: "Actual") ||
                 KpiReport.new(entity: @entity, portfolio_company: company, user:, period: "quarter", as_of:, tag_list: "Actual").tap { |r| r.save!(validate: false) }
        next if Kpi.exists?(kpi_report_id: report.id, name: kpi_name)

        Kpi.new(entity: @entity, portfolio_company: company, kpi_report: report, name: kpi_name, value:, status: :approved).save!(validate: false)
      end
    end
  end

  def folio(name, amount)
    commitment(@fund2, name, amount)
  end

  def fund3_folio(name)
    commitment(@fund3, name, COMMITMENTS.fetch(name) / 2)
  end

  def commitment(fund, name, amount)
    folio_id = "DC-#{fund.name.parameterize}-#{name.parameterize}"
    existing = CapitalCommitment.find_by(fund_id: fund.id, folio_id:)
    return existing if existing

    record = FactoryBot.build(:capital_commitment, fund:, entity: @entity, investor: investor(name), folio_id:)
    record.save!(validate: false)
    record.update_columns(committed_amount_cents: amount * 100)
    record
  end

  def capital_call(fund, name)
    CapitalCall.find_by(fund_id: fund.id, name:) || FactoryBot.build(:capital_call, fund:, entity: @entity, name:).tap { |c| c.save!(validate: false) }
  end

  # due is the rupees still due (late); a nil due is an investor who has paid their small call
  def remit(call, commitment, due)
    return if CapitalRemittance.exists?(capital_call_id: call.id, capital_commitment_id: commitment.id)

    amount = due || 200_000
    record = FactoryBot.build(:capital_remittance, capital_call: call, fund: call.fund, entity: @entity, investor: commitment.investor,
                                                   capital_commitment: commitment, status: due ? "Pending" : "Paid", folio_id: commitment.folio_id)
    record.save!(validate: false)
    record.update_columns(call_amount_cents: amount * 100, collected_amount_cents: due ? 0 : amount * 100)
  end

  # Kotak Family Office: Rs 56 crore in Fund II, a side letter that sets the fee at 2.25% and the Q3 fee entry with its breakdown
  def scenario_kotak
    kotak = commitment(@fund2, "Kotak Family Office", 560_000_000)
    unless SideLetter.exists?(capital_commitment_id: kotak.id)
      meera = User.find_by!(entity_id: @entity.id, first_name: "Meera")
      document = FactoryBot.build(:document, entity: @entity, owner: kotak, name: "Side Letter", user: meera, folder: kotak.document_folder || Folder.first)
      document.save!(validate: false)
      letter = FactoryBot.build(:side_letter, capital_commitment: kotak, entity: @entity, document: document, notes: "Section 4: management fee 2.25%")
      letter.save!(validate: false)
    end
    return if AccountEntry.exists?(capital_commitment_id: kotak.id, name: "Management Fee Q3", reporting_date: Date.new(2026, 9, 30))

    entry = FactoryBot.build(:account_entry, capital_commitment: kotak, entity: @entity, fund: @fund2, investor: kotak.investor, folio_id: kotak.folio_id,
                                             reporting_date: Date.new(2026, 9, 30), entry_type: "Fees", name: "Management Fee Q3", notes: nil)
    entry.json_fields = { "rate" => 2.25, "base" => 560_000_000.0, "days" => 92, "late_close_adjustment" => -25_890.41 }
    entry.save!(validate: false)
    entry.update_columns(amount_cents: 315_000_000, explanation: ["Management fee for the quarter ended 30/09/2026"])
  end

  # Nair Trust: a Call 4 remittance, a notice, and nobody subscribed to receive it (no stakeholder user is created)
  def scenario_nair
    remit(capital_call(@fund2, "Call 4"), commitment(@fund2, "Nair Trust", 10_000_000), 2_000_000)
  end

  # Arora Holdings: Rs 1.7 crore committed, Rs 85 lakh called on Call 4, a Rs 85 lakh payment recorded but not verified, so Pending
  def scenario_arora
    arora = commitment(@fund2, "Arora Holdings", 17_000_000)
    call4 = capital_call(@fund2, "Call 4")
    remit(call4, arora, 8_500_000)
    remittance = CapitalRemittance.find_by!(capital_call_id: call4.id, capital_commitment_id: arora.id)
    return if CapitalRemittancePayment.exists?(capital_remittance_id: remittance.id)

    payment = CapitalRemittancePayment.new(capital_remittance: remittance, fund: @fund2, entity: @entity, investor: arora.investor,
                                           payment_date: Date.new(2026, 12, 10), reference_no: "ARORA-0412")
    payment.save!(validate: false)
    payment.update_columns(amount_cents: 850_000_000, folio_amount_cents: 850_000_000)
  end

  # Fund VII, ₹100 crore from seven investors, two of them below ₹1 crore. JarvisComplianceDemo adds the rules and runs them
  def scenario_compliance
    fund_seven = fund("Fund VII")
    { "Anil Kulkarni" => 240_000_000, "Bhavna Shah" => 230_000_000, "Chetan Rao" => 220_000_000, "Deepa Menon" => 210_000_000,
      "Esha Kapoor" => 89_000_000, "Gita Nair" => 6_000_000, "Kavita Desai" => 5_000_000 }.each { |name, amount| commitment(fund_seven, name, amount) }
  end

  # Iyer Ventures: the Call 4 notice email bounced, mailbox full
  def scenario_iyer
    remit(capital_call(@fund2, "Call 4"), commitment(@fund2, "Iyer Ventures", 12_000_000), 2_400_000)
    return if EmailBounceEvent.exists?(entity_id: @entity.id, recipient_email: "accounts@iyer-ventures.example")

    EmailBounceEvent.new(entity_id: @entity.id, event_type: "bounce", bounce_type: "Transient", bounce_subtype: "MailboxFull",
                         recipient_email: "accounts@iyer-ventures.example", diagnostic_code: "mailbox full", occurred_at: Time.zone.parse("2026-12-10 09:00")).save!(validate: false)
  end

  # Fund II's Call 5 is not approved and Bhavna Shah's remittance on it has no notice
  def scenario_call5
    unapproved_call("Call 5")
  end

  def scenario_call6
    unapproved_call("Call 6")
  end

  # Mehta & Sons: 20% of Rs 3.1 crore = Rs 62 lakh called on Call 4
  def scenario_mehta
    remit(capital_call(@fund2, "Call 4"), commitment(@fund2, "Mehta & Sons", 31_000_000), 6_200_000)
  end

  def unapproved_call(name)
    call = capital_call(@fund2, name)
    call.update_columns(approved: false)
    bhavna = commitment(@fund2, "Bhavna Shah", COMMITMENTS.fetch("Bhavna Shah"))
    remit(call, bhavna, 1_000_000)
  end
end
