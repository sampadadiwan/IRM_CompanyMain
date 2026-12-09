# One read of a fund's bank feed (openspec/changes/plaid-bank-feed, design ④, D5). Called by PlaidProvider#sync_pass
# inside the framework's IntegrationPassJob (single-flight, retries, Activity counts).
#
#   item/get (consent)  →  transactions/sync pages from the saved cursor  →  keep / skip / withdraw  →  one transaction:
#   rows + cursor  →  if anything changed, BankFeedReconcile matches each open call
#
# - H4 posted money-in on a chosen account, in the fund's currency, is kept (BankFeedDeposit)
# - E9 pending, E11 money out, E12 other currency, E13 an account not chosen: skipped and counted
# - E10 a pending one replaced by its posted one: only the posted one is ever kept
# - E14 the same transaction again: updated in place, counted skipped when unchanged
# - E15 Plaid's pagination mutation: restart from the saved cursor (at most 3 times, then Transient)
# - E16 a failure part-way: nothing is written and the cursor stays, so the next read re-reads the same pages
# - E20 consent ending within 7 days: one warning per end date; E21/E22 withdrawn deposits
# - E27 a read that changed nothing starts no reconciliation
class PlaidFeedSync
  MAX_PAGES = 20
  MAX_RESTARTS = 3
  CONSENT_WARN_WITHIN = 7.days

  def initialize(connection, run, api)
    @connection = connection
    @run = run
    @api = api
    @fund = connection.owner
    @skipped = Hash.new(0)
  end

  # @return [Hash] {read:, written:, skipped:, failed:, detail:}
  def call
    token = @connection.credentials_hash["access_token"]
    raise IntegrationProvider::Refused.new("no access token", plain: "Plaid refused CapHive's access (no access)") if token.blank?

    note_consent(@api.item_get(token)["item"])
    added, removed, cursor, more = read_all(token)
    kept = added.filter_map { |t| keep_or_skip(t) }
    written, withdrawn = persist(kept, removed, cursor)
    # D6, E27 — only a read that changed the fund's deposits starts matching; E31 — say so when there is no agent
    matched = BankFeedReconcile.enqueue(@fund, @connection) if written.positive? || withdrawn.positive?
    note_agent(matched)
    # A read that hit the page limit continues at once (the next pass starts from the cursor just saved)
    IntegrationPush.nudge!(@connection) if more

    { read: added.size + removed.size, written:, skipped: @skipped.values.sum, failed: 0, detail: detail(withdrawn, matched) }
  end

  private

  # [added + modified transactions, removed ids, next cursor, more left?] — every page from the saved cursor (D5)
  def read_all(token)
    restarts = 0
    begin
      cursor = @connection.settings_hash["sync_cursor"]
      changes = []
      removed = []
      pages = 0
      loop do
        page = @api.transactions_sync(access_token: token, cursor:)
        changes.concat(Array(page["added"]) + Array(page["modified"]))
        removed.concat(Array(page["removed"]).filter_map { |r| r["transaction_id"] })
        cursor = page["next_cursor"]
        pages += 1
        return [changes, removed, cursor, page["has_more"] == true] if page["has_more"] != true || pages >= MAX_PAGES
      end
    rescue PlaidClient::Mutation
      # E15 — Plaid's data moved under the pages: start the whole read again from the saved cursor
      restarts += 1
      raise IntegrationProvider::Transient, "Plaid's transactions kept changing while being read" if restarts > MAX_RESTARTS

      retry
    end
  end

  # The kept row's attributes, or nil (counted as skipped with its reason)
  def keep_or_skip(txn)
    reason = skip_reason(txn)
    if reason
      @skipped[reason] += 1
      return nil
    end

    account = accounts_by_id[txn["account_id"].to_s]
    { "transaction_id" => txn["transaction_id"].to_s.first(100), "account_id" => txn["account_id"].to_s.first(100),
      "account_mask" => account["mask"].to_s.first(10), "date" => Date.iso8601(txn["date"].to_s),
      # Plaid's amount is negative for money in (A-key concept: sign convention)
      "amount_cents" => (-txn["amount"].to_d * 100).round(2), "currency" => txn["iso_currency_code"].to_s.first(5),
      "description" => (txn["original_description"].presence || txn["name"]).to_s.first(1000),
      "counterparty_name" => Array(txn["counterparties"]).first&.dig("name")&.to_s&.first(255) }
  rescue Date::Error
    @skipped["unreadable"] += 1
    nil
  end

  def skip_reason(txn)
    return "pending" if txn["pending"] == true # E9, E10
    return "other account" unless accounts_by_id.key?(txn["account_id"].to_s) # E13
    return "outgoing" unless txn["amount"].to_d.negative? # E11
    return "other currency" unless txn["iso_currency_code"].to_s.casecmp?(@fund.currency.to_s) # E12

    nil
  end

  def accounts_by_id
    @accounts_by_id ||= Array(@connection.settings_hash["accounts"]).index_by { |a| a["id"].to_s }
  end

  # One transaction: new rows inserted, changed rows updated, removed rows withdrawn or deleted, and the cursor saved —
  # a failure leaves everything (cursor included) as it was (E16). @return [written, withdrawn]
  def persist(kept, removed_ids, cursor)
    written = 0
    withdrawn = 0
    alerts = []
    BankFeedDeposit.transaction do
      written = write_rows(kept)
      withdrawn, alerts = withdraw(removed_ids - kept.pluck("transaction_id"))
      settings = @connection.reload.settings_hash.merge("sync_cursor" => cursor, "last_read_at" => Time.current.iso8601)
      @connection.update_columns(settings:, updated_at: Time.current)
    end
    # E22 — after the commit: one email per withdrawn deposit that had been recorded
    alerts.each { |payment_id| @connection.notify_deposit_withdrawn!(payment_id) }
    [written, withdrawn]
  end

  # New rows in one insert; changed rows updated one by one (rare: a bank correcting a posted deposit)
  def write_rows(kept)
    return 0 if kept.empty?

    existing = BankFeedDeposit.where(integration_connection_id: @connection.id, transaction_id: kept.pluck("transaction_id"))
                              .index_by(&:transaction_id)
    fresh, changed = kept.partition { |row| existing[row["transaction_id"]].nil? }
    if fresh.any?
      base = { "entity_id" => @connection.entity_id, "fund_id" => @fund.id, "integration_connection_id" => @connection.id }
      BankFeedDeposit.insert_all!(fresh.uniq { |r| r["transaction_id"] }.map { |row| base.merge(row) })
    end
    updated = changed.count do |row|
      record = existing[row["transaction_id"]]
      record.assign_attributes(row.except("transaction_id").merge("withdrawn_at" => nil))
      next false unless record.changed?

      record.save!
      true
    end
    @skipped["unchanged"] += changed.size - updated # E14
    fresh.size + updated
  end

  # E21 — a removed deposit no payment came from is deleted; E22 — one a payment came from is kept, withdrawn once.
  # @return [count, payment ids to alert about]
  def withdraw(ids)
    return [0, []] if ids.empty?

    rows = BankFeedDeposit.where(integration_connection_id: @connection.id, transaction_id: ids, withdrawn_at: nil).to_a
    return [0, []] if rows.empty?

    payments = CapitalRemittancePayment.where(fund_id: @fund.id, reference_no: rows.map(&:reference_no)).pluck(:reference_no, :id).to_h
    recorded, unrecorded = rows.partition { |r| payments.key?(r.reference_no) }
    BankFeedDeposit.where(id: unrecorded.map(&:id)).delete_all if unrecorded.any?
    BankFeedDeposit.where(id: recorded.map(&:id)).update_all(withdrawn_at: Time.current, updated_at: Time.current) if recorded.any?
    [rows.size, recorded.map { |r| payments[r.reference_no] }]
  end

  # E20 — the consent end date on the connection; one warning per date within 7 days
  def note_consent(item)
    expires_at = item&.dig("consent_expiration_time").presence&.then { |t| Time.zone.parse(t.to_s) }
    settings = @connection.settings_hash
    settings = settings.merge("consent_expires_at" => expires_at&.iso8601)
    warn = expires_at && expires_at <= CONSENT_WARN_WITHIN.from_now && settings["consent_warned_for"] != expires_at.to_date.iso8601
    settings["consent_warned_for"] = expires_at.to_date.iso8601 if warn
    @connection.update_columns(settings:, updated_at: Time.current)
    @connection.notify_consent_expiring!(expires_at.to_date) if warn
  end

  # Activity's line under the counts, e.g. "Skipped: 1 pending, 1 outgoing · 1 withdrawn by the bank"
  # E31 — the card shows the warning while the firm has no agent; a later match clears it
  def note_agent(matched)
    return if matched.nil?

    missing = matched == :agent_missing
    return if @connection.settings_hash["agent_missing"] == missing

    @connection.update_columns(settings: @connection.settings_hash.merge("agent_missing" => missing), updated_at: Time.current)
  end

  def detail(withdrawn, matched = nil)
    parts = []
    parts << BankFeedReconcile::AGENT_MISSING if matched == :agent_missing
    parts << "Skipped: #{@skipped.map { |reason, n| "#{n} #{reason}" }.join(', ')}" if @skipped.any?
    parts << "#{withdrawn} withdrawn by the bank" if withdrawn.positive?
    parts.join(" · ").presence
  end
end
