# Connect links in bulk (openspec/changes/integration-portfolio-scale § 2): every portfolio company of the firm with,
# for one company-owned connector (Xero today), whether it is connected and where its newest connect link stands —
# so the fund sends links to many founders at once and chases the ones who haven't connected.
module IntegrationPortfolioLinks
  Row = Data.define(:investor, :connection, :link, :status) do
    def email = link&.email.presence || investor.primary_email
  end

  STATUSES = {
    "connected" => %w[Connected success], "opened" => ["Link opened", "info"], "sent" => ["Link sent", "primary"],
    "expired" => ["Link expired", "warning"], "not_sent" => ["Not sent", "secondary"]
  }.freeze
  LIMIT = 500
  MAX_SEND = 100

  module_function

  # The providers whose connections belong to a portfolio company
  def providers = IntegrationProviders.all.select { |p| !p.coming_soon? && p.owner_types.include?("Investor") }

  def rows(entity, provider_key)
    investors = Investor.where(entity_id: entity.id, category: "Portfolio Company").order(:investor_name).limit(LIMIT)
                        .select(:id, :entity_id, :investor_name, :primary_email, :category).to_a
    ids = investors.map(&:id)
    connections = IntegrationConnection.not_disconnected.where(entity_id: entity.id, provider: provider_key, owner_type: "Investor", owner_id: ids)
                                       .select(:id, :owner_id, :name, :status, :settings, :entity_id, :provider).index_by(&:owner_id)
    links = IntegrationConnectLink.where(entity_id: entity.id, provider: provider_key, investor_id: ids, replaced_at: nil)
                                  .order(:id).to_a.index_by(&:investor_id) # the newest per company
    investors.map do |investor|
      connection = connections[investor.id]
      link = links[investor.id]
      status = if connection then "connected"
               elsif link.nil? then "not_sent"
               else link.state.then { |s| s == "connected" ? "sent" : s } # used, but its connection since disconnected
               end
      Row.new(investor:, connection:, link:, status:)
    end
  end

  def counts(rows) = STATUSES.keys.index_with { |key| rows.count { |row| row.status == key } }

  # Sends one link per chosen company: { investor_id => email }. Companies already connected are skipped.
  # @return [Hash] sent:, skipped: [names], invalid: [names]
  def send_links!(entity:, provider:, user:, emails:, simulated:)
    investors = Investor.where(entity_id: entity.id, category: "Portfolio Company", id: emails.keys).index_by(&:id)
    connected = IntegrationConnection.not_disconnected.where(entity_id: entity.id, provider: provider.key, owner_type: "Investor",
                                                             owner_id: investors.keys).pluck(:owner_id).to_set
    out = { sent: 0, skipped: [], invalid: [] }
    emails.first(MAX_SEND).each do |investor_id, email|
      investor = investors[investor_id]
      next unless investor
      next out[:skipped] << investor.investor_name if connected.include?(investor.id)

      link, token = IntegrationConnectLink.issue!(entity:, investor:, provider: provider.key, email:, user:)
      link.update_columns(simulated:) if simulated
      IntegrationMailer.with(entity_id: entity.id, link_id: link.id, token:).connect_link.deliver_later
      out[:sent] += 1
    rescue ActiveRecord::RecordInvalid
      out[:invalid] << investor.investor_name
    end
    out
  end
end
