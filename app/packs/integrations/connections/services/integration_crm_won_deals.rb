# Won deals in, for any CRM connector (crm-connectors-hubspot-dynamics ③; the same rules as SalesforceProvider#
# sync_pass, which Salesforce keeps): each fetched deal becomes or refreshes a review item (the same item fields
# whatever the CRM, cut to the CRM's own limits), one alert per fetch that adds items, and the cursor moves to the
# newest change seen (inclusive next time; items de-duplicate). Worked examples HS H6, E6, E7; DY H11, E12, E13.
module IntegrationCrmWonDeals
  # Review item key → [CapHive inbound mapping key, text limit]
  ITEM_FIELDS = { "name" => ["name", 120], "account_id" => ["account", nil], "account_name" => ["account_name", 255], "amount" => ["amount", nil],
                  "currency" => ["currency", nil], "close_date" => ["close_date", nil], "stage" => ["stage", nil], "owner" => ["owner", 121] }.freeze

  Deal = Data.define(:external_id, :fields, :modified_at)

  module_function

  # Where the last fetch got to (the connection time on the first fetch)
  def cursor(connection, key)
    Time.zone.parse(connection.settings_hash.dig("cursors", key).presence || connection.connected_at.utc.iso8601)
  end

  # The review item's fields from a deal: the block answers the value of a mapped CRM field name
  def item_fields(inbound)
    ITEM_FIELDS.to_h do |item_key, (key, limit)|
      field = inbound.field_for(key)
      value = field ? yield(field) : nil
      value = value.to_s.first(limit) if limit
      [item_key, value]
    end
  end

  # @param deals [Array<Deal>]
  # @return [Hash] {read:, written:, skipped:, failed:}
  def store(connection, type, cursor_key, deals)
    counts = { read: deals.size, written: 0, skipped: 0, failed: 0 }
    new_items = 0
    deals.each do |deal|
      outcome = IntegrationReviewItem.upsert_from!(connection, type, deal.external_id, deal.fields)
      outcome == :unchanged ? counts[:skipped] += 1 : counts[:written] += 1
      new_items += 1 if %i[new returned].include?(outcome)
    end
    advance_cursor(connection, cursor_key, deals.filter_map(&:modified_at).max)
    connection.notify_new_items!(new_items) if new_items.positive?
    counts
  end

  def advance_cursor(connection, key, newest)
    return unless newest

    cursors = connection.reload.settings_hash.fetch("cursors", {}).merge(key => newest.utc.iso8601(3))
    connection.update!(settings: connection.settings_hash.merge("cursors" => cursors))
  end
end
