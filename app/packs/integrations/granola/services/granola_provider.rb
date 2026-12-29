# The Granola connector (openspec/changes/granola-notes-sync, card ①): investor meeting summaries from Granola, filed as
# notes in CapHive. One way, Granola → CapHive. Granola's API has keys rather than a sign-in, so an admin pastes the
# firm's workspace key (connect_by_key?); it is checked with one read before anything is saved, then kept encrypted.
# Worked examples H7, E11, E12, X1, X3, X9.
class GranolaProvider < IntegrationProvider
  KEY_FORMAT = /\Agrn_[A-Za-z0-9_-]{4,200}\z/
  KEY_REJECTED = "Granola rejected this API key. Check it and try again.".freeze

  # X3 — the firm already has a live connection of this kind
  class AlreadyConnected < StandardError; end

  def key = "granola"
  def label = "Granola"
  def description = "Investor meeting summaries from Granola, filed as notes"
  def capabilities = %i[pull]
  def pass_interval = 15.minutes
  def connect_by_key? = true
  def explains_refusals? = true
  # The firm's workspace, or one person's own Granola (D4)
  def owner_types = %w[Entity User]

  # Card ② — one read of what changed; the framework schedules, retries and reports it
  def sync_pass(connection, _run)
    skip_absent_owner!(connection) if connection.owner_type == "User"
    GranolaSync.new(connection, client_for(connection)).call
  end

  # Needs no app registered with Granola, so it is connectable in every region
  def configured? = true

  # There is no sign-in: anything that tries one is refused
  def authorize_host = "granola.invalid"
  def authorize_url(**) = raise(ActiveRecord::RecordNotFound, "Granola has no sign-in")
  def exchange_code(**) = raise(IntegrationProvider::Rejected.new("no sign-in", plain: "Granola has no sign-in"))
  def exchange_code_for(**) = exchange_code

  # H7 — check the key, then save. The firm's row is locked so two admins connecting together can't both pass the
  # "already connected" check. A simulated connection and a real one don't block each other.
  # @raise [Refused, Transient, Rejected] from the check, [AlreadyConnected]
  def connect!(owner:, api_key:, user:, simulated: false)
    # Asked first so a second connection is refused without calling Granola, and again under the lock
    raise AlreadyConnected if connected?(owner, simulated:)

    api_key = simulated_key if simulated
    entity = owner.is_a?(User) ? owner.entity : owner
    check_key!(api_key, entity_id: entity.id, simulated:)
    connection = IntegrationConnection.transaction do
      Entity.where(id: entity.id).lock.pluck(:id)
      raise AlreadyConnected if connected?(owner, simulated:)

      IntegrationConnection.create_from_grant!(entity:, owner:, provider: self, grant: grant_for(api_key, simulated:, owner:), user:)
    end
    IntegrationPassJob.perform_later(connection.id, "manual", user&.id)
    connection
  end

  # The same connection with a new key: settings, and where reading stopped, are kept (X4)
  def reconnect_with!(connection, api_key:, user:)
    check_key!(api_key, entity_id: connection.entity_id, simulated: connection.simulated?)
    connection.reconnect!(grant_for(api_key, simulated: connection.simulated?, owner: connection.owner), user)
    IntegrationPassJob.perform_later(connection.id, "manual", user&.id)
    connection
  end

  def client_for(connection)
    GranolaClient.new(http: http_for(connection), api_key: connection.credentials_hash["api_key"],
                      spacing: connection.simulated? ? 0 : GranolaClient::SPACING)
  end

  # [grant, nil] — IntegrationSimulation's form path
  def simulated_form_grant(_owner) = [grant_for(simulated_key, simulated: true), nil]

  def simulated_connection_name = "Granola · Workspace (simulated)"

  # Starting data: an investor meeting, an internal one and one with a public email address, all in the last few days
  def simulated_dynamic_seed(_connection)
    [["Q3 check-in", 3, "jane@acmepension.example", "- Reaffirmed Fund III\n- Asked for the Q3 report"],
     ["Weekly partners' meeting", 2, "raj@caphive-demo.example", "- Pipeline review"],
     ["Intro call", 1, "stranger@gmail.com", "- First conversation"]].map do |title, days, attendee, summary|
      at = days.days.ago.change(hour: 10).utc.iso8601
      { "record_type" => "Note",
        "fields" => { "Title" => title, "OwnerName" => "Priya (simulated)", "OwnerEmail" => "priya@caphive-demo.example",
                      "MeetingAt" => at, "CreatedAt" => at, "Attendees" => "priya@caphive-demo.example, #{attendee}", "Summary" => summary } }
    end
  end

  private

  # E23, E28 — a person who has left the firm, or whose user was deleted: their own Granola is not read any more
  def skip_absent_owner!(connection)
    return if GranolaMeetingMatch.staff?(connection.owner, connection.entity_id)

    who = connection.owner&.full_name || "The person this belongs to"
    raise IntegrationProvider::Skip.new("owner absent", plain: "#{who} is not signed in to #{connection.entity.name} at the moment")
  end

  def connected?(owner, simulated:)
    entity_id = owner.is_a?(User) ? owner.entity_id : owner.id
    IntegrationConnection.where(entity_id:, provider: key, owner:).not_disconnected.any? { |c| c.simulated? == simulated }
  end

  # X1 — one read of one meeting: Granola has no "who am I" call
  def check_key!(api_key, entity_id:, simulated:)
    raise IntegrationProvider::Refused.new("key format", plain: KEY_REJECTED) unless api_key.to_s.match?(KEY_FORMAT)

    http = simulated ? http_for_simulated_signin(entity_id) : real_http
    GranolaClient.new(http:, api_key:).list_notes(page_size: 1)
  end

  # Only the last 4 characters are kept outside the encrypted column
  def grant_for(api_key, simulated: false, owner: nil)
    personal = owner.is_a?(User)
    name = personal ? "Granola · #{owner.full_name.first(60)}#{' (simulated)' if simulated}" : simulated_or_workspace_name(simulated)
    settings = { "key_last4" => api_key.last(4) }
    settings["simulated"] = true if simulated
    Grant.new(credentials: { "api_key" => api_key }, expires_at: nil, external_account_id: nil,
              external_account_name: "#{personal ? 'Personal' : 'Workspace'} key grn_••••#{api_key.last(4)}", name:, settings:)
  end

  def simulated_or_workspace_name(simulated) = simulated ? simulated_connection_name : "Granola · Workspace"

  def simulated_key = "grn_sim#{SecureRandom.alphanumeric(24)}"
end
