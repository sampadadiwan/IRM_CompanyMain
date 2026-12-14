# Accept on a review item (salesforce-connector card ⑦, D4): the investor (an existing one the admin can
# access, or a new one) and a commitment to the chosen fund, created with CapHive's own rules and
# policies as the admin, in one transaction — a refusal anywhere rolls all of it back, including a new
# investor. The commitment starts with onboarding not completed. The item records who accepted; the
# opportunity is linked to the commitment and the account to the investor. Worked examples H6, H7, X6.
module IntegrationReviewAccept
  Result = Data.define(:ok, :record, :errors) do
    def message = errors.to_sentence
  end

  class Refusal < StandardError
    attr_reader :errors

    def initialize(errors)
      @errors = Array(errors).compact_blank.presence || ["That couldn't be saved."]
      super(@errors.to_sentence)
    end
  end

  module_function

  def call(item, user, params)
    connection = item.integration_connection
    commitment = ActiveRecord::Base.transaction do
      item.lock!
      raise Refusal, "This item was already #{item.status}." unless item.pending?

      fund = Pundit.policy_scope!(user, Fund).where(entity_id: connection.entity_id).find_by(id: params[:fund_id])
      raise Refusal, "Pick a fund." unless fund

      investor = investor_for(connection, user, params, item)
      created = create_commitment!(user, connection, fund, investor, amount(params), params)
      link_records(connection, item, investor, created)
      item.accept!(user, created)
      created
    end
    Result.new(ok: true, record: commitment, errors: [])
  rescue Refusal => e
    Result.new(ok: false, record: nil, errors: e.errors)
  end

  def amount(params)
    value = BigDecimal(params[:amount].to_s.delete(",").presence || "0")
    raise Refusal, "Enter the committed amount." unless value.positive?

    value
  rescue ArgumentError
    raise Refusal, "Enter the committed amount."
  end

  # H7 — an existing investor in the admin's scope; H6 — a new one, with CapHive's investor rules
  def investor_for(connection, user, params, item)
    if params[:investor_id].present?
      investor = Pundit.policy_scope!(user, Investor).where(entity_id: connection.entity_id).find_by(id: params[:investor_id])
      return investor || raise(Refusal, "You don't have access to that investor.")
    end

    investor = Investor.new(entity_id: connection.entity_id, investor_name: params[:investor_name].presence || item.fields["account_name"],
                            primary_email: params[:primary_email].to_s.strip, category: "LP")
    raise Refusal, "You can't add investors." unless Pundit.policy!(user, investor).create?
    raise Refusal, investor.errors.full_messages unless investor.save

    investor
  end

  # X6 — the commitment's own rules (folio unique in the fund, …) decide, with their messages
  def create_commitment!(user, connection, fund, investor, amount, params)
    commitment = CapitalCommitment.new(entity_id: connection.entity_id, fund:, investor:, folio_id: params[:folio_id].to_s.strip,
                                       unit_type: fund.unit_types.to_s.split(",").first&.strip, fund_close: "First Close",
                                       folio_currency: fund.currency, commitment_date: Time.zone.today,
                                       orig_folio_committed_amount_cents: (amount * 100).round, onboarding_completed: false,
                                       notes: "Accepted from #{connection.provider_label}")
    raise Refusal, "You can't add a commitment to that fund." unless Pundit.policy!(user, commitment).create?

    result = CapitalCommitmentCreate.call(capital_commitment: commitment)
    raise Refusal, commitment.errors.full_messages.presence || Array(result[:errors]) unless result.success?

    commitment
  end

  def link_records(connection, item, investor, commitment)
    begin
      IntegrationRecordLink.link!(connection, commitment, external_type: item.external_type, external_id: item.external_id, origin: "external",
                                                          fingerprint: item.fingerprint)
    rescue IntegrationRecordLink::Conflict # design review defect 3 — a message, not a 500
      raise Refusal, "This #{connection.provider_label} #{item.external_type} is already linked to another commitment."
    end
    account = item.fields["account_id"].presence
    return unless account && IntegrationRecordLink.find_for_local(connection, investor, "Account").nil?

    message = IntegrationMatcher.link!(connection, investor, account)
    raise Refusal, message if message
  end
end
