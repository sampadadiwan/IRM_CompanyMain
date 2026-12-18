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
      COMMITMENTS.each_key { |name| remit(call4, @folios.fetch(name), LATE_ON_CALL_4[name]) }
      FUND_III.each { |name| remit(call5, fund3_folio(name), 500_000) }
    end
    @created_users ? @password : nil
  end

  private

  def firm
    entity = Entity.find_by(name: FIRM) || FactoryBot.create(:entity, name: FIRM, entity_type: "Investment Fund")
    entity.permissions.set(:enable_mcp)
    entity.permissions.set(:enable_jarvis)
    entity.save!(validate: false)
    setting = entity.entity_setting || entity.create_entity_setting!
    setting.update!(mcp_enabled: true, mcp_allowed_roles_list: %w[employee company_admin])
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
end
