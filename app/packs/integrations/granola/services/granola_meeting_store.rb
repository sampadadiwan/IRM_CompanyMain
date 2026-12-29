# The one row per meeting per firm (openspec/changes/granola-notes-sync, card ③, D2, D3): an IntegrationReviewItem whose
# status says filed, waiting, ignored or discarded. Several keys can return the same meeting, so exactly one connection
# holds it; the framework's unique index is per connection, hence the firm-wide lookup and the lock.
# The summary is never stored here. Worked examples E1, E8, E18, E19.
class GranolaMeetingStore
  TYPE = "Meeting".freeze
  MAX_ATTENDEES = 20
  MAX_SUGGESTIONS = 5

  def self.connections_of(entity_id)
    IntegrationConnection.where(entity_id:, provider: "granola")
  end

  # A Granola time as Time, or nil. Compared as times: the same moment can be written in two ways
  def self.time(text)
    Time.iso8601(text.to_s)
  rescue ArgumentError
    nil
  end

  def initialize(connection)
    @connection = connection
  end

  # { Granola id => row } across all the firm's Granola connections, in one query per page
  def known(ids)
    IntegrationReviewItem.where(integration_connection_id: self.class.connections_of(@connection.entity_id).select(:id),
                                external_type: TYPE, external_id: ids)
                         .includes(integration_connection: :owner).index_by(&:external_id)
  end

  def find(id) = known([id])[id]

  # Everything written for one meeting happens in here: the firm's Granola connections are locked in id order, so two
  # connections, or a sync and a reviewer, can't both file it. The lock is the transaction's first statement, so what is
  # read after it is current. No request to Granola is made inside.
  def locked
    IntegrationConnection.transaction do
      self.class.connections_of(@connection.entity_id).order(:id).lock.pluck(:id)
      yield
    end
  end

  # What to do with a listed meeting, before fetching it: :fetch, :adopt (only take the row over) or :skip
  def plan(note, item)
    return :fetch if item.nil?

    changed = self.class.time(item.fields["updated_at"]) != self.class.time(note["updated_at"])
    if mine?(item)
      # E8 — Edge case: a discarded meeting stays discarded, whatever changes
      return item.status == "dismissed" || !changed ? :skip : :fetch
    end
    return :skip unless may_take_over?(item, note)

    # The owner's own key is read even when nothing changed: only it returns the private notes (E1)
    item.status != "dismissed" && (changed || owned_by?(@connection, note)) ? :fetch : :adopt
  end

  # D3 — a disconnected connection gives its meetings up (E18); a workspace gives one up to its owner's own key (E1)
  def may_take_over?(item, note)
    holder = item.integration_connection
    holder.disconnected? || (owned_by?(@connection, note) && !owned_by?(holder, note))
  end

  def mine?(item) = item.integration_connection_id == @connection.id

  # A person's own connection, for a meeting that person owns
  def owned_by?(connection, note)
    connection.owner_type == "User" && connection.owner&.email.to_s.casecmp?(note.dig("owner", "email").to_s)
  end

  # The row and its note links move to this connection (their connection can't be edited, so they are written again and
  # the old ones deleted). Links whose note was deleted move too, or the deleted note would come back (E7).
  def take_over!(item)
    moved = IntegrationReviewItem.create!(
      item.attributes.except("id", "integration_connection_id", "created_at", "updated_at").merge("integration_connection_id" => @connection.id)
    )
    links = links_of(item)
    rows = links.map { |link| link.attributes.except("id").merge("integration_connection_id" => @connection.id) }
    IntegrationRecordLink.where(id: links.map(&:id)).delete_all
    IntegrationRecordLink.insert_all!(rows) if rows.any?
    item.destroy!
    moved
  end

  # Granola ids are letters and digits after "not_", so the only wildcard here is the last one
  def links_of(item)
    IntegrationRecordLink.where(integration_connection_id: item.integration_connection_id, external_type: TYPE)
                         .where("external_id LIKE ?", "#{item.external_id}/%").to_a
  end

  def save!(item, payload, status:, reason: nil, investor_ids: [])
    item ||= IntegrationReviewItem.new(entity_id: @connection.entity_id, integration_connection: @connection,
                                       external_type: TYPE, external_id: payload["id"])
    item.update!(status:, fields: fields_for(payload, reason, investor_ids))
    item
  end

  private

  # Who, when and why; never the summary. Lengths keep it under the row's 4 KB
  def fields_for(payload, reason, investor_ids)
    emails = GranolaMeetingMatch.emails(payload)
    { "title" => payload["title"].to_s.strip.first(200), "meeting_at" => GranolaNoteContent.new(payload).meeting_at&.iso8601,
      "owner_name" => payload.dig("owner", "name").to_s.first(100), "owner_email" => payload.dig("owner", "email").to_s.first(100),
      "attendees" => emails.first(MAX_ATTENDEES).map { |email| email.first(80) }, "attendee_count" => emails.size,
      "reason" => reason, "investor_ids" => investor_ids.first(MAX_SUGGESTIONS), "url" => GranolaNoteContent.safe_url(payload["web_url"]),
      "updated_at" => payload["updated_at"], "private_notes" => GranolaNoteContent.new(payload).private_notes? }
  end
end
