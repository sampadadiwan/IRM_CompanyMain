# The only writer of notes from Granola (card ⑤, D6, D7). Always called inside GranolaMeetingStore#locked.
# - One note per meeting per investor, for ever: the record link remembers it, even after the note is deleted (H3, E7).
# - A note someone edited in CapHive is never written again: its text no longer matches the link's fingerprint (E6).
# - The investor's last interaction becomes the meeting's date when that is later. Saving any note sets it to today
#   (Note#update_investor), so it is put right in the same transaction and the notes code stays as it is (E4).
# Worked examples H2, H4–H6, H8, E4–E7.
class GranolaNoteFiler
  Counts = Struct.new(:written, :skipped, keyword_init: true)
  TAG = "granola".freeze

  def initialize(store)
    @store = store
  end

  # @return [Counts] the row is Filed afterwards
  def file!(item, payload, investors, author:, contacts: {}, reviewer: nil)
    content = GranolaNoteContent.new(payload)
    done = @store.links_of(item).map(&:external_id)
    notes = investors.reject { |investor| done.include?(link_id(item, investor)) }.map do |investor|
      note = Note.new(entity_id: item.entity_id, user: author, owner: investor, tags: TAG, touch_point: contacts[investor.id])
      write!(note, content)
      IntegrationRecordLink.link!(item.integration_connection, note, external_type: GranolaMeetingStore::TYPE, external_id: link_id(item, investor),
                                                                     origin: "external", fingerprint: fingerprint(note))
      note
    end
    item.fields = item.fields.merge("investor_ids" => investors.map(&:id), "reason" => nil)
    item.accept!(reviewer, notes.first || item.record)
    Counts.new(written: notes.size, skipped: investors.size - notes.size)
  end

  # H6 — Happy path: Granola changed, so the notes nobody edited follow. Never creates one.
  def refresh!(item, payload)
    dated = GranolaMeetingStore.time(item.fields["meeting_at"])&.to_date
    content = GranolaNoteContent.new(payload)
    links = @store.links_of(item)
    # A workspace key can't see the owner's private notes, so it must not write a note without them over one that has them
    return Counts.new(written: 0, skipped: links.size) if item.fields["private_notes"] && !@store.owned_by?(item.integration_connection, payload)

    # Locked, text too, so an edit being saved at this moment is seen and kept
    notes = Note.where(id: links.map(&:local_id)).order(:id).lock.includes(:owner).index_by(&:id)
    texts = ActionText::RichText.where(record_type: "Note", record_id: notes.keys, name: "details").order(:id).lock.index_by(&:record_id)
    written = links.count do |link|
      note = notes[link.local_id]
      next false if note&.owner.nil? # E7 — Edge case: deleted in CapHive
      # E6 — Edge case: its text or its date was edited in CapHive
      next false if IntegrationCaptureKinds.plain_text_fingerprint(texts[note.id]) != link.fingerprint || (dated && note.on != dated)

      follow!(note, content, link)
    end
    Counts.new(written:, skipped: links.size - written)
  end

  private

  # @return [Boolean] false when the note can't be saved any more (its contact left the investor): it stays as it is,
  #   instead of failing every later sync (E24)
  def follow!(note, content, link)
    write!(note, content)
    link.touch_sync!(fingerprint(note))
    true
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.warn("[integrations] granola note left as it is note=#{note.id} error=#{e.class}")
    false
  end

  def write!(note, content)
    investor = note.owner
    before = investor.last_interaction_date
    note.on = content.on
    note.details = content.html
    note.save!
    investor.update_columns(last_interaction_date: [before, content.on].compact.max)
  end

  # Of the text as stored: reloaded, so what is compared later is what was saved
  def fingerprint(note) = IntegrationCaptureKinds.plain_text_fingerprint(note.reload.details)

  def link_id(item, investor) = "#{item.external_id}/#{investor.id}"
end
