# One fetched meeting to its place: filed, waiting, ignored, refreshed or left alone. Used by the sync and by Re-match,
# so both follow the same rules (cards ③ → ④ → ⑤). Everything is decided again under the lock.
class GranolaMeetingImport
  # outcome: "accepted", "pending", "ignored" or nil when nothing was done
  Outcome = Struct.new(:status, :written, :skipped, keyword_init: true)
  STATUS = { file: "pending", review: "pending", ignore: "ignored" }.freeze

  def initialize(connection)
    @connection = connection
    @store = GranolaMeetingStore.new(connection)
    @filer = GranolaNoteFiler.new(@store)
  end

  def call(payload)
    @store.locked do
      item = @store.find(payload["id"])
      if item && !@store.mine?(item)
        next nothing unless @store.may_take_over?(item, payload)

        item = @store.take_over!(item)
      end

      case item&.status
      when "dismissed" then nothing # E8
      when "accepted" then refresh(item, payload)
      else route(item, payload)
      end
    end
  end

  # Only moves the row to this connection (nothing to read again)
  def adopt(note)
    @store.locked do
      item = @store.find(note["id"])
      @store.take_over!(item) if item && !@store.mine?(item) && @store.may_take_over?(item, note)
    end
  end

  private

  def refresh(item, payload)
    counts = @filer.refresh!(item, payload)
    private_notes, meeting_at = item.fields.values_at("private_notes", "meeting_at")
    @store.save!(item, payload, status: "accepted", investor_ids: item.fields["investor_ids"])
    # Nothing written: the row keeps describing the note as it is. That it has private notes, and its date — or a later
    # sync that may write it would take the old date for a person's correction (E27)
    item.update!(fields: item.fields.merge("meeting_at" => meeting_at, "private_notes" => private_notes)) if counts.written.zero?
    Outcome.new(status: "accepted", written: counts.written, skipped: counts.skipped)
  end

  def route(item, payload)
    match = GranolaMeetingMatch.call(@connection, payload)
    waiting = item&.status == "pending"
    # E19 — Edge case: what waits for a person stays waiting; only its suggestions change
    status = waiting ? "pending" : STATUS.fetch(match.decision)
    reason = waiting && match.decision == :file ? "one_now" : match.reason
    item = @store.save!(item, payload, status:, reason:, investor_ids: match.investors.map(&:id))
    return Outcome.new(status:, written: 0, skipped: 0) if waiting || match.decision != :file

    # H2 — Happy path: one investor. The row and its note are saved together or not at all (X10)
    counts = @filer.file!(item, payload, match.investors, author: match.author, contacts: match.contacts)
    Outcome.new(status: "accepted", written: counts.written, skipped: counts.skipped)
  end

  def nothing = Outcome.new(status: nil, written: 0, skipped: 0)
end
