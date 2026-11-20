# Prepares a firm for integration demos (integration-showcase, card ①): a demo fund with 20 sample LPs
# and commitments, created through CapHive's own services (the patterns of lib/tasks/support/
# ops_demo_entity.rb), and a simulated Slack connection whose simulated Slack users mirror the firm's
# active users by email. Idempotent: a prepared firm gets nothing new. Worked examples H1, E1.
class IntegrationShowcaseSeed
  FUND_NAME = "Showcase Fund I".freeze
  UNIT_TYPE = "Class A".freeze
  LP_COUNT = 20
  NOTE = "Integration showcase demo data (Simulators › Scenarios).".freeze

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
    return showcase if showcase.ready? # E1

    data = showcase.data.dup
    data["fund_id"] ||= create_fund.id
    fund = Fund.find(data["fund_id"])
    data["investor_ids"] = create_commitments(fund) if Array(data["investor_ids"]).empty?
    data["slack_connection_id"] ||= create_slack_connection.id
    mirror_slack_users(IntegrationConnection.find(data["slack_connection_id"]))
    showcase.update!(data:, status: "ready", error_message: nil)
    showcase
  rescue StandardError => e
    showcase&.update_columns(status: "failed", error_message: e.message.truncate(255))
    raise
  end

  private

  def create_fund
    start = @today - 1.year
    Fund.create!(entity: @entity, name: FUND_NAME, currency: currency, unit_types: UNIT_TYPE, category: "Category II",
                 start_date: start, first_close_date: start, details: NOTE)
  end

  # One folio per LP through CapitalCommitmentCreate, with an approved KYC (as ops_demo does)
  def create_commitments(fund)
    (1..LP_COUNT).map do |i|
      investor = new_investor(format("Showcase LP %02d", i))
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
    @entity.investors.create!(investor_name: name, investor_entity:, category: "LP", primary_email: email, city: "Mumbai")
  end

  def approved_kyc(investor)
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

  def create_slack_connection
    IntegrationSimulation.new(execute: true, out: StringIO.new, actor: @actor).connect("slack", @entity.id).connection
  end

  # Simulated Slack users = the firm's active users, so a Slack action maps to a real CapHive user
  def mirror_slack_users(connection)
    known = connection.integration_simulated_records.live.of_type("User").map { |r| r.fields["email"] }
    @entity.employees.active.find_each do |user|
      next if known.include?(user.email)

      IntegrationSimulatedRecord.write!(connection, "User", { "name" => user.full_name.presence || user.email, "email" => user.email },
                                        origin: "seed")
    end
  end

  def currency
    @entity.currency.presence || "INR"
  end
end
