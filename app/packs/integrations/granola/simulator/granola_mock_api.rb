# Granola's API, mocked in process for simulated connections (granola-notes-sync, LLD › Test Plumbing). Only what
# GranolaClient calls: list notes (newest first, created_after / updated_after, cursor pages of at most 30) and get note.
# Anything but a GET is refused, so a write to Granola could not pass unnoticed (E12). Meetings are the simulator
# store's Note records; deleting one in the console makes it 404, as in Granola.
class GranolaMockApi
  HOSTS = [GranolaClient::HOST].freeze
  # A key a scenario or a tester can use to be refused (X1)
  BAD_KEY_PREFIX = "grn_bad".freeze
  # … and one whose workspace stopped paying (X12)
  LAPSED_KEY_PREFIX = "grn_lapsed".freeze

  def hosts = HOSTS

  def call(env)
    request = Rack::Request.new(env)
    @connection = env["integrations.connection"]
    fault = IntegrationSimulatorFault.consume!(@connection)
    if fault
      env["integrations.fault"] = fault["kind"]
      return fault_response(fault)
    end
    return error(403, "SUBSCRIPTION_INACTIVE") if key(request).start_with?(LAPSED_KEY_PREFIX)
    return error(401, "INVALID_API_KEY") unless valid_key?(request)
    return error(405, "METHOD_NOT_ALLOWED") unless request.get?

    case request.path
    when "/v1/notes" then list(request.params)
    when %r{\A/v1/notes/(not_[a-zA-Z0-9]{14})\z} then show(Regexp.last_match(1))
    else error(404, "NOT_FOUND")
    end
  end

  private

  # Before a connection exists (the check on Connect) any well-formed key is good, except the bad one
  def valid_key?(request)
    key(request).start_with?("grn_") && !key(request).start_with?(BAD_KEY_PREFIX)
  end

  def key(request) = request.get_header("HTTP_AUTHORIZATION").to_s.delete_prefix("Bearer ")

  def notes
    return [] unless @connection&.persisted?

    IntegrationSimulatedRecord.live.of_type("Note").where(integration_connection_id: @connection.id).to_a
  end

  # Both dates apply together; the cursor is the offset of the next page
  def list(params)
    rows = notes.select { |n| after?(created_at(n), params["created_after"]) && after?(updated_at(n), params["updated_after"]) }
                .sort_by { |n| [created_at(n), n.id] }.reverse
    size = (params["page_size"].presence || 10).to_i.clamp(1, GranolaClient::PAGE_SIZE)
    from = params["cursor"].to_i
    more = rows.size > from + size
    json(200, notes: rows[from, size].to_a.map { |n| summary_json(n) }, hasMore: more, cursor: more ? (from + size).to_s : nil)
  end

  def show(id)
    note = notes.find { |n| n.external_id == id }
    return error(404, "NOTE_NOT_FOUND") unless note

    f = note.fields
    json(200, summary_json(note).merge(
                deleted_at: nil, calendar_event: calendar_event(note), attachments: [], folder_membership: [],
                attendees: emails(f["Attendees"]).map { |email| { name: nil, email: } },
                summary_text: f["Summary"].to_s, summary_markdown: f["Summary"], transcript: nil,
                private_notes_text: private_notes(f), private_notes_markdown: private_notes(f)
              ))
  end

  def summary_json(note)
    { id: note.external_id, object: "note", title: note.fields["Title"], created_at: created_at(note).iso8601, updated_at: updated_at(note).iso8601,
      owner: { name: note.fields["OwnerName"], email: note.fields["OwnerEmail"] }, web_url: "https://notes.granola.ai/d/#{note.external_id}" }
  end

  def calendar_event(note)
    return nil if note.fields["MeetingAt"].blank?

    { event_title: note.fields["Title"], invitees: emails(note.fields["Attendees"]).map { |email| { email: } }, organiser: note.fields["OwnerEmail"],
      calendar_event_id: "sim_#{note.id}", scheduled_start_time: note.fields["MeetingAt"], scheduled_end_time: nil }
  end

  # As in Granola: only for a key that belongs to the note's owner, never for a workspace key
  def private_notes(fields)
    owner = @connection.owner
    fields["PrivateNotes"] if owner.is_a?(User) && owner.email.casecmp?(fields["OwnerEmail"].to_s)
  end

  def created_at(note) = time(note.fields["CreatedAt"]) || note.created_at.utc
  # An edit in the console moves updated_at, as an edit in Granola does
  def updated_at(note) = time(note.fields["UpdatedAt"]) || note.updated_at.utc
  def emails(text) = text.to_s.split(/[,\s]+/).compact_blank

  def after?(value, limit)
    limit = time(limit)
    limit.nil? || value > limit
  end

  def time(text)
    Time.iso8601(text.to_s).utc
  rescue ArgumentError
    nil
  end

  def fault_response(fault)
    case fault["kind"]
    when "refused" then error(401, "INVALID_API_KEY")
    when "rate_limited" then error(429, "RATE_LIMITED", "Retry-After" => "5")
    when "unavailable" then error(503, "SERVICE_UNAVAILABLE")
    else error(400, "INVALID_REQUEST")
    end
  end

  def error(status, code, extra = {}) = json(status, { code:, message: code.humanize }, extra)
  def json(status, body, extra = {}) = [status, { "Content-Type" => "application/json" }.merge(extra), [body.to_json]]
end
