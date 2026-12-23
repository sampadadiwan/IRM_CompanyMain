# Re-match all (card ⑥): matches the newest ignored meetings again, after contacts were added. The user's access to each
# connection is checked again here. Worked example E9 (one at a time) covers the rules; this only repeats them.
class GranolaRematchJob < ApplicationJob
  queue_as :low

  MAX = 500

  def perform(connection_ids, user_id)
    user = User.find(user_id)
    GranolaMeetingPolicy.connections(user).where(id: connection_ids).find_each do |connection|
      next unless connection.deliverable? && connection.provider_enabled?

      rematch(connection)
    end
  end

  private

  def rematch(connection)
    client = connection.connector.client_for(connection)
    import = GranolaMeetingImport.new(connection)
    connection.integration_review_items.where(external_type: GranolaMeetingStore::TYPE).with_status("ignored").newest_first.limit(MAX).each do |item|
      payload = client.get_note(item.external_id)
      import.call(payload) if payload
    rescue ActiveRecord::ActiveRecordError => e
      ExceptionNotifier.notify_exception(e, data: { connection: connection.id, note: item.external_id })
    end
  rescue IntegrationProvider::Error => e
    # A refusal or an outage: the next sync reports it and tries again; the rest stay ignored
    Rails.logger.warn("[integrations] granola rematch stopped connection=#{connection.id} error=#{e.class}")
  end
end
