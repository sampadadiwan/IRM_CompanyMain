# Words and lookups for Granola Meetings, the page and the connection's Meetings tab (granola-notes-sync, card ⑥).
module GranolaMeetingsHelper
  # status => [tab label, colour, what the count means]
  GRANOLA_STATUSES = {
    "pending" => ["To review", "warning", "Meetings waiting for someone to choose the investor"],
    "accepted" => ["Filed", "success", "Meetings with a note on an investor"],
    "ignored" => ["Ignored", "secondary", "Meetings with nobody your firm knows. No note was made and no summary is kept"],
    "dismissed" => ["Discarded", "info", "Meetings someone chose not to file. They stay discarded"]
  }.freeze

  GRANOLA_REASONS = {
    "several" => "More than one investor is on it",
    "domain_only" => "Only the email domain matches",
    "no_access" => "The meeting's owner can't open this investor",
    "no_author" => "Nobody on your team to file it as",
    "one_now" => "It matches one investor now. Check it and file it",
    "only_staff" => "Only your own team was on it",
    "nobody_known" => "Nobody on it is a contact of an investor"
  }.freeze

  GRANOLA_EMPTY = {
    "pending" => ["Nothing to review.", "Meetings appear here when CapHive isn't certain which investor they belong to."],
    "accepted" => ["Nothing filed yet.", "A meeting with one investor's contact on it is filed by itself at the next sync."],
    "ignored" => ["Nothing ignored.", "Meetings with nobody your firm knows are listed here."],
    "dismissed" => ["Nothing discarded.", "Meetings someone discards are listed here."]
  }.freeze

  def granola_reason(item, suggested)
    return "It no longer matches an investor. File it yourself, or discard it" if item.status == "pending" && Array(item.fields["investor_ids"]).empty?

    text = GRANOLA_REASONS.fetch(item.fields["reason"], "CapHive isn't certain which investor it belongs to")
    suggested.empty? && item.status == "pending" ? "#{text}. You can't see the investors it matched" : text
  end

  def granola_meeting_time(item)
    at = GranolaMeetingStore.time(item.fields["meeting_at"])
    at ? l(at.in_time_zone) : "—"
  end

  # Frame of the list: its own page, or the Meetings tab of one connection
  def granola_frame(connection) = connection ? "integration_connection_meetings" : "granola_meetings"

  # { investor id => investor } the viewer can open, for every row at once; the others are never named
  def granola_investors(items)
    ids = items.flat_map { |item| Array(item.fields["investor_ids"]) }.uniq
    ids.empty? ? {} : policy_scope(Investor).where(entity_id: current_user.entity_id, id: ids).index_by(&:id)
  end

  # { "not_…/12" => note id }, only notes that still exist; two queries for the page
  def granola_notes(items)
    keys = items.flat_map { |item| Array(item.fields["investor_ids"]).map { |id| "#{item.external_id}/#{id}" } }
    return {} if keys.empty?

    links = IntegrationRecordLink.where(integration_connection_id: items.map(&:integration_connection_id).uniq, external_type: GranolaMeetingStore::TYPE,
                                        external_id: keys).pluck(:external_id, :local_id).to_h
    existing = Note.where(id: links.values).pluck(:id).to_set
    links.select { |_key, id| existing.include?(id) }
  end
end
