# Pairs a firm's investors with the CRM's accounts (salesforce-connector card ②, D3): suggestions are
# exact names unique on both sides and are never saved by themselves; an admin confirms them or picks an
# account by searching. One investor ↔ one account per connection, both ways. Worked examples H3, H4,
# E9, E10, X5.
module IntegrationMatcher
  BATCH = 100
  Suggestion = Data.define(:investor_id, :investor_name, :account_id)

  module_function

  def links(connection) = IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "Investor", external_type: "Account")

  # The firm's unmatched investors whose name is one account's name, and only theirs (E9)
  def suggest(connection)
    matched_ids = links(connection).pluck(:local_id)
    linked_accounts = links(connection).pluck(:external_id).to_set
    investors = connection.entity.investors.where.not(id: matched_ids).pluck(:id, :investor_name)
    duplicate_names = investors.map(&:last).tally.select { |_, n| n > 1 }.keys
    candidates = investors.reject { |_, name| duplicate_names.include?(name) }
    candidates.each_slice(BATCH).flat_map do |batch|
      accounts = connection.connector.accounts_named(connection, batch.map(&:last))
      batch.filter_map do |id, name|
        ids = Array(accounts[name])
        Suggestion.new(investor_id: id, investor_name: name, account_id: ids.first) if ids.size == 1 && linked_accounts.exclude?(ids.first)
      end
    end
  end

  # @param pairs [[investor_id, account_id]] (≤ 100)
  # @return [count, [messages]] — existing matches are loaded in two queries and new ones inserted in one
  def confirm!(connection, pairs)
    investors = connection.entity.investors.where(id: pairs.map(&:first)).pluck(:id, :investor_name).to_h
    by_account = links(connection).where(external_id: pairs.map(&:last)).pluck(:external_id, :local_id).to_h
    matched = links(connection).where(local_id: investors.keys).pluck(:local_id).to_set
    messages = []
    rows = []
    pairs.each do |investor_id, account_id|
      next unless investors.key?(investor_id.to_i)
      next if matched.include?(investor_id.to_i) # already matched (unmatch first to change it)

      if (other = by_account[account_id])
        messages << "That #{connection.provider_label} Account is already matched to #{investors[other] || 'another investor'}." unless other == investor_id.to_i
        next
      end
      rows << link_row(connection, investor_id.to_i, account_id)
      by_account[account_id] = investor_id.to_i
      matched << investor_id.to_i
    end
    IntegrationRecordLink.insert_all(rows) if rows.any?
    [rows.size, messages]
  end

  def link_row(connection, investor_id, account_id)
    now = Time.current
    { entity_id: connection.entity_id, integration_connection_id: connection.id, local_type: "Investor", local_id: investor_id,
      external_type: "Account", external_id: account_id.to_s.first(64), origin: "external", last_synced_at: now, created_at: now, updated_at: now }
  end

  # H4, X5 — nil when linked, else the reason in words
  def link!(connection, investor, account_id)
    other = IntegrationRecordLink.find_for_external(connection, "Account", account_id)
    return nil if other && other.local_type == "Investor" && other.local_id == investor.id
    return "That #{connection.provider_label} Account is already matched to #{other.local&.investor_name || 'another investor'}." if other

    existing = IntegrationRecordLink.find_for_local(connection, investor, "Account")
    existing&.destroy!
    IntegrationRecordLink.link!(connection, investor, external_type: "Account", external_id: account_id.to_s.first(64), origin: "external")
    nil
  rescue IntegrationRecordLink::Conflict
    "That #{connection.provider_label} Account is already matched to another investor."
  end

  # E10 — no further figures for this investor
  def unmatch!(connection, investor_id)
    links(connection).where(local_id: investor_id).destroy_all
  end
end
