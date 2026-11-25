# What needs attention across firms' connections (openspec/changes/integration-health-console D1): one row per
# connection that is not disconnected, with the issues CapHive support acts on before the firm notices.
# Simulated connections are left out unless asked for. Credentials are never read.
module IntegrationHealth
  Row = Data.define(:connection, :entity_name, :issues)

  ISSUES = {
    "needs_reconnect" => "Needs reconnecting", "sync_failing" => "Failing", "quiet" => "No success for 2 days",
    "api_low" => "API limit low", "not_enabled" => "Not enabled for the firm", "paused_long" => "Paused over 30 days"
  }.freeze
  QUIET_AFTER = 48.hours
  PAUSED_LONG = 30.days
  COLUMNS = %i[id entity_id owner_type owner_id provider name status settings connected_at paused_at last_success_at
               first_failed_at last_error last_pass_started_at updated_at].freeze
  LIMIT = 1_000

  module_function

  # @param entity_ids [Array<Integer>, nil] nil = every firm
  # @return [Array<Row>] connections with at least one issue first, then the rest when all: true
  def rows(entity_ids:, simulated: false, all: false, now: Time.current)
    scope = IntegrationConnection.not_disconnected.select(*COLUMNS).order(:entity_id, :provider, :id).limit(LIMIT)
    scope = scope.where(entity_id: entity_ids) unless entity_ids.nil?
    connections = scope.to_a
    connections.reject!(&:simulated?) unless simulated
    entities = Entity.where(id: connections.map(&:entity_id).uniq).select(:id, :name, :enabled_integrations).index_by(&:id)
    connections.filter_map do |connection|
      entity = entities[connection.entity_id]
      issues = issues_of(connection, entity, now)
      Row.new(connection:, entity_name: entity&.name.to_s, issues:) if all || issues.any?
    end.sort_by { |row| [row.issues.empty? ? 1 : 0, row.entity_name, row.connection.provider] }
  end

  def issues_of(connection, entity, now)
    issues = []
    issues << "needs_reconnect" if connection.status == "needs_reconnect"
    issues << "sync_failing" if connection.status == "sync_failing"
    issues << "not_enabled" if entity && !connection.simulated? && !IntegrationProviders.enabled?(entity, connection.provider)
    issues << "paused_long" if connection.status == "paused" && connection.paused_at && connection.paused_at < now - PAUSED_LONG
    issues << "quiet" if quiet?(connection, now)
    issues << "api_low" if api_low?(connection)
    issues
  end

  # A connected connection that fetches on its own and hasn't worked for two days
  def quiet?(connection, now)
    return false unless connection.status == "connected"

    connector = connection.connector
    # Tally fetches nothing on its own (its books arrive as uploads)
    return false if connector.respond_to?(:scheduled_passes?) && !connector.scheduled_passes?

    connector.pull? && (connection.last_success_at || connection.connected_at) < now - QUIET_AFTER
  rescue IntegrationProviders::Unknown
    false
  end

  # Salesforce's org-wide API allowance or Xero's daily limit, from the last answer
  def api_low?(connection)
    settings = connection.settings_hash
    usage = settings["api_usage"]
    return true if usage.is_a?(Hash) && usage["max"].to_i.positive? && (1 - (usage["used"].to_f / usage["max"])) < 0.2

    left = settings["day_remaining"]
    left.present? && settings["day_remaining_on"] == Time.zone.today.iso8601 && left.to_f / XeroClient::DAY_LIMIT < 0.1
  end

  def counts(rows) = ISSUES.keys.index_with { |key| rows.count { |row| row.issues.include?(key) } }
end
