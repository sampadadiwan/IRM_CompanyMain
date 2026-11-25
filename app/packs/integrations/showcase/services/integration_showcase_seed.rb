# Prepares a firm for integration demos (integration-showcase, card ①): a demo fund with 20 sample LPs
# and commitments, created through CapHive's own services (the patterns of lib/tasks/support/
# ops_demo_entity.rb), and a simulated Slack connection whose simulated Slack users are the firm's active
# users (SlackProvider#simulated_dynamic_seed), plus simulated Salesforce, Xero and a webhook receiver. Idempotent: a prepared firm gets nothing new. Worked examples H1, E1.
class IntegrationShowcaseSeed
  FUND_NAME = "Showcase Fund I".freeze
  UNIT_TYPE = "Class A".freeze
  LP_COUNT = 20
  NOTE = "Integration showcase demo data (Simulators › Scenarios).".freeze
  PORTCO_NAME = "Showcase Portco".freeze
  # accounting-connectors ⑥ — one portfolio company per accounting system
  BOOKS_PORTCO_NAMES = { "quickbooks" => "Showcase Retail", "zoho_books" => "Showcase SaaS", "tally" => "Showcase Traders" }.freeze

  def initialize(entity:, actor: nil)
    @entity = entity
    @actor = actor
    @today = Time.zone.today
  end

  # @return [IntegrationShowcase]
  def call
    showcase = IntegrationShowcase.find_or_create_by!(entity: @entity) do |s|
      s.data = {}
      s.prepared_by = @actor
    end
    return showcase if showcase.complete? # E1 — a firm prepared before M2/M3 gets Salesforce / Xero added

    # Each stage reuses what an earlier, interrupted attempt created, and progress is saved as it goes,
    # so Prepare can always be run again after a failure
    showcase.update!(status: "preparing", error_message: nil)
    data = showcase.data.dup
    data["fund_id"] ||= find_or_create_fund.id
    showcase.update!(data:)
    fund = Fund.find(data["fund_id"])
    data["investor_ids"] = create_commitments(fund) if Array(data["investor_ids"]).size < LP_COUNT
    showcase.update!(data:)
    data["slack_connection_id"] ||= create_slack_connection.id
    showcase.update!(data:)
    # M2 — a simulated Salesforce org with an Account for each showcase LP (its dynamic starting data)
    data["salesforce_connection_id"] ||= IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @actor)
                                                              .connect("salesforce", @entity.id).connection.id
    showcase.update!(data:)
    # M3 (xero-connector H12) — a portfolio company with the standard KPIs and a simulated Xero
    data["portco_id"] ||= find_or_create_portco.id
    showcase.update!(data:)
    data["xero_connection_id"] ||= create_xero_connection(data["portco_id"]).id
    showcase.update!(data:)
    # integration-webhook-out H6 — a simulated webhook receiver (no sign-in; the simulated address)
    data["webhook_connection_id"] ||= IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @actor)
                                                           .connect("webhook", @entity.id).connection.id
    showcase.update!(data:)
    # crm-connectors-hubspot-dynamics ⑦ — simulated HubSpot and Dynamics 365, a company / account per LP
    IntegrationShowcase::CRM_KEYS.each do |key|
      data["#{key}_connection_id"] ||= IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @actor).connect(key, @entity.id).connection.id
      showcase.update!(data:)
    end
    # accounting-connectors ⑥ — a portfolio company per accounting system, with the standard KPIs and simulated books
    IntegrationShowcase::BOOKS_KEYS.each do |key|
      data["#{key}_connection_id"] ||= create_books_connection(key).id
      showcase.update!(data:)
    end
    # xero-fund-ledger-sync H6 — a ledger on Showcase Fund I (demo data; never in production, where the fund
    # team turns the ledger on themselves and the scenario says so)
    data["ledger_seeded"] ||= seed_ledger(fund)
    showcase.update!(data:, status: "ready", error_message: nil)
    showcase
  rescue StandardError => e
    showcase&.update_columns(status: "failed", error_message: e.message.truncate(255))
    raise
  end

  private

  def find_or_create_fund
    Fund.find_by(entity_id: @entity.id, name: FUND_NAME) || create_fund
  end

  def create_fund
    start = @today - 1.year
    Fund.create!(entity: @entity, name: FUND_NAME, currency: currency, unit_types: UNIT_TYPE, category: "Category II",
                 start_date: start, first_close_date: start, details: NOTE)
  end

  # One folio per LP through CapitalCommitmentCreate, with an approved KYC (as ops_demo does)
  def create_commitments(fund)
    (1..LP_COUNT).map do |i|
      investor = new_investor(format("Showcase LP %02d", i))
      next investor.id if CapitalCommitment.exists?(fund_id: fund.id, folio_id: format("SHOW-%02d", i))

      cc = CapitalCommitment.new(entity: @entity, fund:, investor:, investor_kyc: approved_kyc(investor), folio_id: format("SHOW-%02d", i),
                                 unit_type: UNIT_TYPE, fund_close: "First Close", folio_currency: currency,
                                 commitment_date: @today - 1.year, orig_folio_committed_amount_cents: ((i % 5) + 1) * 1_000_000 * 100,
                                 onboarding_completed: true, notes: NOTE)
      result = CapitalCommitmentCreate.call(capital_commitment: cc)
      raise "Showcase commitment #{cc.folio_id}: #{cc.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?

      investor.id
    end
  end

  def new_investor(name)
    email = "showcase+#{Digest::MD5.hexdigest("#{@entity.id}-#{name}").first(10)}@example.com"
    investor_entity = Entity.find_by(primary_email: email) || Entity.create!(name:, entity_type: "Investor", primary_email: email)
    @entity.investors.find_by(investor_name: name) ||
      @entity.investors.create!(investor_name: name, investor_entity:, category: "LP", primary_email: email, city: "Mumbai")
  end

  def approved_kyc(investor)
    existing = InvestorKyc.find_by(entity_id: @entity.id, investor_id: investor.id, verified: true)
    return existing if existing

    tax_id = Digest::MD5.hexdigest("#{@entity.id}-#{investor.investor_name}")[0, 10].upcase
    kyc = InvestorKyc.new(entity: @entity, investor:, full_name: investor.investor_name, kyc_type: "non_individual",
                          residency: "domestic", PAN: tax_id, address: "1 Demo Street, Mumbai", corr_address: "1 Demo Street, Mumbai",
                          bank_name: "Demo Bank", bank_branch: "Mumbai", bank_account_type: "Current",
                          bank_account_number: tax_id.to_i(16).to_s.first(12), ifsc_code: "DEMO0000001",
                          birth_date: Date.new(1975, 1, 1), verified: true, submission_status: "verified")
    kyc.skip_cf_before_save = true if kyc.respond_to?(:skip_cf_before_save=)
    kyc.save!
    kyc
  end

  def find_or_create_portco
    email = "showcase+portco-#{Digest::MD5.hexdigest(@entity.id.to_s).first(8)}@example.com"
    # By name, or by its showcase email if someone renamed it
    @entity.investors.find_by(investor_name: PORTCO_NAME, category: "Portfolio Company") || @entity.investors.find_by(primary_email: email) || begin
      investor_entity = Entity.find_by(primary_email: email) || Entity.create!(name: PORTCO_NAME, entity_type: "Company", primary_email: email)
      @entity.investors.create!(investor_name: PORTCO_NAME, investor_entity:, category: "Portfolio Company", primary_email: email, city: "Bengaluru")
    end
  end

  def create_xero_connection(portco_id)
    connection = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @actor).connect("xero", @entity.id, owner_id: portco_id).connection
    IntegrationAccountMapping.add_standard_kpis!(connection)
    connection
  end

  # Showcase Retail (QuickBooks Online), Showcase SaaS (Zoho Books), Showcase Traders (Tally); found again by its
  # showcase email if renamed
  def create_books_connection(key)
    # Short: the investor's email names a MySQL user-level lock, which may be at most 64 characters
    email = "showcase+books-#{Digest::MD5.hexdigest("#{@entity.id}-#{key}").first(10)}@example.com"
    name = BOOKS_PORTCO_NAMES.fetch(key)
    portco = @entity.investors.find_by(investor_name: name, category: "Portfolio Company") || @entity.investors.find_by(primary_email: email) || begin
      investor_entity = Entity.find_by(primary_email: email) || Entity.create!(name:, entity_type: "Company", primary_email: email)
      @entity.investors.create!(investor_name: name, investor_entity:, category: "Portfolio Company", primary_email: email, city: "Bengaluru")
    end
    connection = IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @actor).connect(key, @entity.id, owner_id: portco.id).connection
    IntegrationAccountMapping.add_standard_kpis!(connection)
    connection
  end

  def create_slack_connection
    IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @actor).connect("slack", @entity.id).connection
  end

  def seed_ledger(fund)
    return false if Rails.env.production?
    return true if FundLedgerSetting.find_by(fund_id: fund.id)&.active?

    FundLedgerDemoSeeder.new(fund, out: nil).run
    FundLedgerSetting.find_by(fund_id: fund.id)&.active? == true
  end

  def currency
    @entity.currency.presence || "INR"
  end
end
