# Drives simulated connections for any entity id in any environment (design D16), behind the
# integrations:simulate:* rake tasks and the staff side of the Simulators page. Dry run unless
# execute: true. Never makes a network call: "connect" runs the connector's real sign-in exchange
# against the vendor's mock API with a consent code issued here (integration-simulated-systems D4, D9).
# Worked examples H20, E44, E45, X19.
class IntegrationSimulation
  class Error < StandardError; end

  Result = Data.define(:ok, :message, :connection)

  # actor: the staff member running it (the Simulators page passes current_user; rake passes nil)
  def initialize(execute: false, out: $stdout, actor: nil)
    @execute = execute
    @out = out
    @actor = actor
  end

  # H20 — a Connected simulated connection for the entity; E44 — dry run reports only
  # owner_id: the portfolio company, for connectors that belong to one (Xero); defaults to the firm's first
  def connect(provider_key, entity_id, owner_id: nil)
    entity = Entity.find_by(id: entity_id) || raise(Error, "No entity #{entity_id}") # X19
    provider = provider_for(provider_key)
    owner = simulation_owner(provider, entity, owner_id)
    name = provider.simulated_connection_name
    return say("Dry run: would create #{name} for #{owner.try(:investor_name) || entity.name} (#{entity.id}). Re-run with EXECUTE=1.") unless @execute

    # Connectors added by a form (webhook endpoints) have no sign-in: the simulated receiver's address
    # (and books that arrive as an uploaded export — Tally, accounting-connectors ④)
    # plaid-bank-feed D2 — Link sign-ins (Plaid) have no OAuth redirect: the sandbox token flow, through the form path
    return connect_by_form(provider, entity, owner) if provider.connect_by_form? || provider.uploads_exports? || provider.link_sign_in? || provider.connect_by_key?

    # Connectors with organisations (Xero): sign in seeing two, and take the first one the firm hasn't
    # connected yet, so a second simulated company (e.g. Showcase Portco beside a demo one) still connects
    choice = provider.chooses_organisation? ? { "organisations" => 2 } : provider.simulated_default_choice
    code = IntegrationSimulatedConsent.issue!(provider_key: provider.key, entity_id: entity.id, user_id: @actor&.id,
                                              redirect_uri: provider.redirect_uri, choice:)
    callback = provider.callback_params(provider.simulated_callback_params(entity_id: entity.id, choice:)) # QuickBooks: realmId
    grant = provider.exchange_code_for(code:, simulated: true, entity_id: entity.id, extra: callback)
    connection = if provider.chooses_organisation?
                   IntegrationOrganisationChoice.connect!(provider:, grant:, tenant: free_tenant(entity, provider, grant), owner:, user: @actor)
                 else
                   IntegrationConnection.create_from_grant!(entity:, owner:, provider:, grant:, user: @actor)
                 end
    say("Created #{connection.name} (connection #{connection.id}) for #{entity.name} (#{entity.id}).", connection)
  rescue IntegrationOrganisationChoice::Taken => e
    raise Error, "That #{provider.organisation_phrase} is already connected to #{e.owner_name}"
  rescue IntegrationProvider::Error => e
    raise Error, "The #{provider_key} mock refused the simulated sign-in: #{e.message}"
  end

  # E45 — make a simulated connection fail like the real system would
  def fail(connection_id, mode)
    connection = simulated_connection(connection_id)
    raise Error, "Mode must be refused or transient" unless %w[refused transient].include?(mode.to_s)
    return say("Dry run: would mark #{connection.name} as #{mode}. Re-run with EXECUTE=1.") unless @execute

    if mode.to_s == "refused"
      connection.mark_needs_reconnect!("Simulated: access refused")
    else
      connection.record_failure!("Simulated: temporarily unavailable")
    end
    say("#{connection.name} is now #{connection.reload.status}.", connection)
  end

  def recover(connection_id)
    connection = simulated_connection(connection_id)
    return say("Dry run: would recover #{connection.name}. Re-run with EXECUTE=1.") unless @execute

    connection.update!(status: "connected") if connection.needs_reconnect?
    connection.record_success!
    say("#{connection.name} is now #{connection.reload.status}.", connection)
  end

  def remove(connection_id)
    connection = simulated_connection(connection_id)
    return say("Dry run: would disconnect #{connection.name}. Re-run with EXECUTE=1.") unless @execute

    connection.disconnect!(@actor)
    say("#{connection.name} disconnected.", connection)
  end

  private

  # integration-webhook-out D10 — a simulated endpoint; its secret is never printed
  def connect_by_form(provider, entity, owner)
    grant, _secret = provider.simulated_form_grant(owner)
    connection = IntegrationConnection.create_from_grant!(entity:, owner:, provider:, grant:, user: @actor)
    say("Created #{connection.name} (connection #{connection.id}) for #{entity.name} (#{entity.id}).", connection)
  end

  def provider_for(provider_key)
    provider = IntegrationProviders.fetch(provider_key)
    raise Error, "Unknown system #{provider_key}" unless provider.simulatable? # X19

    provider
  rescue IntegrationProviders::Unknown
    raise Error, "Unknown system #{provider_key}" # X19
  end

  # Only simulated rows can be driven, so a real client connection is never touched
  def simulated_connection(connection_id)
    connection = IntegrationConnection.find_by(id: connection_id) || raise(Error, "No connection #{connection_id}")
    raise Error, "Connection #{connection_id} is not simulated" unless connection.simulated?

    connection
  end

  def say(message, connection = nil)
    @out.puts(message)
    Result.new(ok: true, message:, connection:)
  end

  def free_tenant(entity, provider, grant)
    tenants = Array(grant.settings["tenants"])
    taken = IntegrationConnection.where(entity_id: entity.id, provider: provider.key, external_account_id: tenants.pluck("tenant_id"))
                                 .not_disconnected.pluck(:external_account_id)
    tenants.find { |t| taken.exclude?(t["tenant_id"]) } || tenants.first # all taken → connect! says which company has it
  end

  def simulation_owner(provider, entity, owner_id)
    return entity if provider.owner_types.include?("Entity")

    # plaid-bank-feed A3 — a bank feed belongs to a USD fund; E42 — each fund has its own account, so without an owner
    # the first USD fund with no bank feed yet (else the first USD fund)
    if provider.key == "plaid"
      funds = Fund.where(entity_id: entity.id).order(:id).select { |f| PlaidProvider.fund_owner?(f) }
      fed = IntegrationConnection.where(entity_id: entity.id, provider: "plaid", owner_type: "Fund").not_disconnected.distinct.pluck(:owner_id)
      return (owner_id ? funds.find { |f| f.id == owner_id.to_i } : funds.find { |f| fed.exclude?(f.id) } || funds.first) ||
             raise(Error, "#{provider.label} connects a USD fund; #{entity.name} has none#{" with id #{owner_id}" if owner_id}")
    end

    if provider.owner_types.include?("Fund")
      # xero-statements-funds D2 — a fund with its ledger on, or with financial statements set up (statements mode)
      candidates = Fund.where(entity_id: entity.id)
      candidates = candidates.where(id: FundLedgerSetting.where(entity_id: entity.id).select(:fund_id))
                             .or(candidates.where(id: FinancialStatementSetting.where(entity_id: entity.id).select(:fund_id)))
      funds = candidates.select { |f| XeroLedgerProvider.fund_books?(f) }
      return (owner_id ? funds.find { |f| f.id == owner_id.to_i } : funds.min_by(&:id)) ||
             raise(Error, "#{provider.label} connects a fund whose ledger is on or whose financial statements are set up; " \
                          "#{entity.name} has none#{" with id #{owner_id}" if owner_id}")
    end

    companies = Investor.where(entity_id: entity.id, category: "Portfolio Company")
    (owner_id ? companies.find_by(id: owner_id) : companies.order(:id).first) ||
      raise(Error, "#{provider.label} connects a portfolio company; #{entity.name} has none#{" with id #{owner_id}" if owner_id}")
  end
end
