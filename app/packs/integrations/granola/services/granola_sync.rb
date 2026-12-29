# One read of what changed in Granola (openspec/changes/granola-notes-sync, card ②). Called by GranolaProvider#sync_pass
# inside the framework's IntegrationPassJob, which retries, counts and reports.
# - Meetings made since 90 days before connecting (E15), changed since the read point (H3).
# - At most 500 are fetched in one pass; the read point then stays, and the next pass skips what is already held (E16).
# - One meeting that fails doesn't stop the others; the pass is Failed and the read point stays, so it is tried again (X10).
class GranolaSync
  FIRST_READ = 90.days
  OVERLAP = 2.minutes
  MAX_FETCHES = 500
  MAX_PAGES = 1_000

  def initialize(connection, client)
    @connection = connection
    @client = client
    @store = GranolaMeetingStore.new(connection)
    @import = GranolaMeetingImport.new(connection)
    @counts = Hash.new(0)
  end

  # @return [Hash] {read:, written:, skipped:, failed:, detail:}
  # @raise [IntegrationProvider::Rejected] with the counts, when a meeting failed
  def call
    started = Time.current
    finished = read_pages
    if @counts[:failed].positive?
      plain = "#{@counts[:failed]} #{'meeting'.pluralize(@counts[:failed])} couldn't be saved. CapHive tries again at the next sync."
      raise IntegrationProvider::Rejected.new("meetings failed", plain:, counts: totals)
    end

    save_read_point(started - OVERLAP) if finished
    totals.merge(detail: detail(finished))
  end

  private

  # @return [Boolean] false when it stopped at the limit
  def read_pages
    since = @connection.connected_at - FIRST_READ
    read_point = current_read_point
    cursor = nil
    MAX_PAGES.times do
      page = @client.list_notes(created_after: since, updated_after: read_point, cursor:)
      # Granola's own filter, checked again: an older meeting that was edited is not read (E15)
      raise IntegrationProvider::Transient, "Granola sent no list of meetings" unless page["notes"].is_a?(Array)

      notes = page["notes"].select { |n| n["id"].to_s.match?(GranolaClient::NOTE_ID) && (GranolaMeetingStore.time(n["created_at"]) || since) >= since }
      return false unless read_page(notes)
      return true if page["hasMore"] != true
      # More to come but no way to ask for it: stop here and try again, or those meetings would never be read
      raise IntegrationProvider::Transient, "Granola sent no next page" if page["cursor"].blank? || page["cursor"] == cursor

      cursor = page["cursor"]
    end
    false
  end

  # E18 — when another of the firm's Granola connections was disconnected since the last read, everything is listed
  # again once: its meetings may not have changed since, and only a listed meeting is taken over
  def current_read_point
    read_point = GranolaMeetingStore.time(@connection.settings_hash["cursor_at"])
    return nil if read_point.nil?

    gone = GranolaMeetingStore.connections_of(@connection.entity_id).where.not(id: @connection.id).exists?(disconnected_at: read_point..)
    gone ? nil : read_point
  end

  # Paused or disconnected while this pass runs: stop at the next meeting
  def stop_unless_running!
    return if IntegrationConnection.exists?(id: @connection.id, status: IntegrationConnection::DELIVERABLE)

    raise IntegrationProvider::Skip.new("stopped", plain: "Stopped: Granola was paused or disconnected during the sync")
  end

  def read_page(notes)
    known = @store.known(notes.pluck("id"))
    notes.each do |note|
      plan = @store.plan(note, known[note["id"]])
      next if plan == :skip
      return false if plan == :fetch && @counts[:read] >= MAX_FETCHES

      stop_unless_running! if plan == :fetch
      each_safely(note) { plan == :adopt ? @import.adopt(note) : read_one(note) }
    end
    true
  end

  def read_one(note)
    @counts[:read] += 1
    payload = @client.get_note(note["id"])
    # Deleted in Granola, or no longer shared with this key. The note in CapHive stays
    return @counts[:skipped] += 1 if payload.nil? || payload["deleted_at"].present?

    outcome = @import.call(payload)
    @counts[:written] += outcome.written
    @counts[:skipped] += outcome.skipped
    @counts[outcome.status] += 1 if outcome.status
  end

  # A refusal or an outage ends the pass; anything else is this meeting's own problem. Its content is never logged
  def each_safely(note)
    yield
  rescue IntegrationProvider::Refused, IntegrationProvider::Transient
    raise
  rescue StandardError => e
    @counts[:failed] += 1
    Rails.logger.error("[integrations] granola meeting failed connection=#{@connection.id} note=#{note['id']} error=#{e.class}")
    ExceptionNotifier.notify_exception(e, data: { connection: @connection.id, note: note["id"] })
  end

  # On freshly read settings, without an audit row for every pass
  def save_read_point(time)
    @connection.reload
    @connection.update_columns(settings: @connection.settings_hash.merge("cursor_at" => time.utc.iso8601), updated_at: Time.current)
  end

  def totals = { read: @counts[:read], written: @counts[:written], skipped: @counts[:skipped], failed: @counts[:failed] }

  # Activity's line under the counts, e.g. "1 to review · 2 ignored"
  def detail(finished)
    parts = []
    parts << "#{@counts['pending']} to review" if @counts["pending"].positive?
    parts << "#{@counts['ignored']} ignored" if @counts["ignored"].positive?
    parts << "More to read at the next sync" unless finished
    parts.join(" · ").presence
  end
end
