# What a person does with one meeting (card ⑥): file it on the investors they choose, discard it, or match it again.
# Granola is asked for the summary first, then everything is written under the lock. Every refusal is a message, not an
# error. Worked examples H4, H5, E8, E9, X6, X7, X11.
class GranolaMeetingReview
  Result = Struct.new(:ok, :message, keyword_init: true)

  BUSY = "Granola is busy. Try again shortly.".freeze
  GONE = "Granola no longer shows this meeting to CapHive. Nothing was filed.".freeze
  RECONNECT = "Reconnect Granola to do this.".freeze
  PAUSED = "Resume Granola to do this.".freeze
  CHOOSE = "Choose at least one investor.".freeze
  NOT_FOUND = "Investor not found.".freeze
  HANDLED = "Someone has already handled this meeting.".freeze

  class Stop < StandardError; end

  def initialize(item, user)
    @item = item
    @user = user
    @connection = item.integration_connection
    @store = GranolaMeetingStore.new(@connection)
  end

  def file(investor_ids)
    answer do
      investors = chosen(investor_ids)
      payload = fetch
      counts = @store.locked do
        item = current!("pending")
        # The usual author; the reviewer when the meeting's owner and the person who connected have both left
        author = GranolaMeetingMatch.author(@connection, payload) || @user
        contacts = GranolaMeetingMatch.contacts_for(item.entity_id, GranolaMeetingMatch.emails(payload))
        @store.save!(item, payload, status: "pending")
        GranolaNoteFiler.new(@store).file!(item, payload, investors, author:, contacts:, reviewer: @user)
      end
      "Filed on #{investors.map(&:investor_name).to_sentence}." if counts
    end
  end

  # E8 — it stays discarded, whatever Granola changes later
  def discard
    answer do
      @store.locked { current!("pending").dismiss!(@user) }
      "Meeting discarded. Nothing was filed."
    end
  end

  # E9 — the same rules as a sync, now that the firm may know someone on it
  def rematch
    answer do
      stop!(HANDLED) unless @item.status == "ignored"
      case GranolaMeetingImport.new(@connection).call(fetch).status
      when "accepted" then "Filed on #{Investor.where(id: filed_ids).pluck(:investor_name).to_sentence}."
      when "pending" then "Moved to To review."
      when "ignored" then "Still nobody your firm knows on this meeting."
      else HANDLED
      end
    end
  end

  private

  def answer
    Result.new(ok: true, message: yield)
  rescue Stop => e
    Result.new(ok: false, message: e.message)
  rescue IntegrationProvider::Transient
    Result.new(ok: false, message: BUSY)
  rescue IntegrationProvider::Error => e
    Result.new(ok: false, message: "#{e.plain || 'Granola refused the request'}. Nothing was changed.")
  rescue ActiveRecord::RecordInvalid => e
    Result.new(ok: false, message: e.record.errors.full_messages.to_sentence.truncate(200))
  end

  def stop!(message) = raise(Stop, message)

  # X6 — another firm's investor, or one this person can't open, refuses the whole request; so does one they may not
  # add a note to
  def chosen(investor_ids)
    ids = Array(investor_ids).map(&:to_i).select(&:positive?).uniq
    stop!(CHOOSE) if ids.empty? # X11

    investors = Pundit.policy_scope!(@user, Investor).where(entity_id: @item.entity_id, id: ids).to_a
    allowed = investors.size == ids.size && investors.all? do |investor|
      Pundit.policy!(@user, Note.new(entity_id: @item.entity_id, user: @user, owner: investor)).create?
    end
    stop!(NOT_FOUND) unless allowed

    investors
  end

  def fetch
    stop!(PAUSED) if @connection.paused?
    stop!(RECONNECT) unless @connection.deliverable? && @connection.provider_enabled? # X7

    @connection.connector.client_for(@connection).get_note(@item.external_id) || stop!(GONE)
  end

  # Read again under the lock: another person, or a sync, may have been first
  def current!(status)
    item = @store.find(@item.external_id)
    stop!(HANDLED) unless item && @store.mine?(item) && item.status == status
    item
  end

  def filed_ids = @store.find(@item.external_id)&.fields&.fetch("investor_ids", [])
end
