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
  def connect(provider_key, entity_id)
    entity = Entity.find_by(id: entity_id) || raise(Error, "No entity #{entity_id}") # X19
    provider = provider_for(provider_key)
    name = provider.simulated_connection_name
    return say("Dry run: would create #{name} for #{entity.name} (#{entity.id}). Re-run with EXECUTE=1.") unless @execute

    code = IntegrationSimulatedConsent.issue!(provider_key: provider.key, entity_id: entity.id, user_id: @actor&.id,
                                              redirect_uri: provider.redirect_uri, choice: provider.simulated_default_choice)
    grant = provider.exchange_code(code:, simulated: true, entity_id: entity.id)
    connection = IntegrationConnection.create_from_grant!(entity:, owner: entity, provider:, grant:, user: @actor)
    say("Created #{connection.name} (connection #{connection.id}) for #{entity.name} (#{entity.id}).", connection)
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
end
