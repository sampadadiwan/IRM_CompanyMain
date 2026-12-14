# Alert emails for integration connections. Lives in the integrations pack (not EntityMailer) so core
# never references integrations constants (design "Changed during the build", log 1).
class IntegrationMailer < ApplicationMailer
  # X2 — Error case: the other system refused CapHive's access
  def needs_reconnect
    setup_defaults
    load_connection
    send_mail(subject: "Action required: reconnect #{@entity.name}'s #{@connection.provider_label} connection")
  end

  # E7 — Edge case: no success for 24 hours
  def sync_failing
    setup_defaults
    load_connection
    send_mail(subject: "#{@entity.name}'s #{@connection.provider_label} connection is failing")
  end

  # xero-connector H1 — the founder's connect link (the token exists only here)
  def connect_link
    setup_defaults
    @link = IntegrationConnectLink.find_by!(id: params[:link_id], entity_id: @entity.id)
    @provider_label = @link.connector.label
    base = URI.parse(ENV.fetch("BASE_URL", "http://localhost:3000"))
    sub_domain = @entity.safe_sub_domain
    host = sub_domain ? "#{sub_domain}.#{ENV.fetch('DOMAIN', base.host)}" : base.host
    @link_url = connect_link_url(params[:token], host:, protocol: base.scheme, port: base.port)
    # The founder isn't a CapHive user: the address the admin typed (the firm's sandbox addresses in a sandbox)
    @to = @entity.entity_setting.sandbox ? @entity.entity_setting.sandbox_emails : @link.email
    send_mail(subject: "#{@entity.name} asks #{@link.investor.investor_name} to connect #{@provider_label}")
  end

  # salesforce-two-way-sync E1 — matched Accounts deleted or merged in the other system, now unmatched. In the CRM's
  # own word (HubSpot: Company; crm-two-way-read-back E4); the link opens the Matches tab.
  def accounts_gone
    setup_defaults
    load_connection(tab: "matches")
    @count = params[:count].to_i
    @accounts = @count == 1 ? @connection.connector.account_word : @connection.connector.account_word.pluralize
    send_mail(subject: "#{@count} #{@connection.provider_label} #{@accounts} to match again")
  end

  # salesforce-connector H13 — records pulled in, waiting for review
  def new_items
    setup_defaults
    load_connection
    @count = params[:count].to_i
    send_mail(subject: "#{@count} won #{@connection.deal_word.pluralize(@count)} to review in #{@connection.provider_label}")
  end

  # plaid-bank-feed E20 — the bank's consent to Plaid ends within 7 days: reconnect before then
  def consent_expiring
    setup_defaults
    load_connection
    @expires_on = Date.parse(params[:expires_on].to_s)
    send_mail(subject: "Reconnect #{@connection.name} before #{I18n.l(@expires_on, format: :email, locale: :en)}")
  end

  # plaid-bank-feed E22 — the bank withdrew a deposit CapHive had already recorded as a payment
  def deposit_withdrawn
    setup_defaults
    load_connection(tab: "activity")
    @payment_id = params[:payment_id].to_i
    @bank = @connection.settings_hash["institution_name"].presence || "The bank"
    send_mail(subject: "#{@bank} withdrew a deposit already recorded as payment ##{@payment_id} — check it")
  end

  # integration-entitlements H2 — a firm asks CapHive support to enable a connector (to support, not the firm)
  def enable_request
    @entity = Entity.find(params[:entity_id])
    @requester = User.find_by(id: params[:user_id], entity_id: @entity.id)
    @provider_label = IntegrationProviders.fetch(params[:provider_key]).label
    @provider_key = params[:provider_key]
    mail(to: ENV.fetch("SUPPORT_EMAIL_TO", "support@caphive.com"), reply_to: @requester&.email,
         subject: "#{@entity.name} asks to enable #{@provider_label}")
  end

  private

  # Scoped to the email's entity; the link uses the firm's sub-domain only when it is a safe single
  # label (Entity#safe_sub_domain), else the main site (security item 15).
  def load_connection(tab: params[:count] ? "review" : nil)
    @connection = IntegrationConnection.find_by!(id: params[:integration_connection_id], entity_id: @entity.id)
    sub_domain = @entity.safe_sub_domain
    base = URI.parse(ENV.fetch("BASE_URL", "http://localhost:3000"))
    host = sub_domain ? "#{sub_domain}.#{ENV.fetch('DOMAIN', base.host)}" : base.host
    @connection_url = integration_connection_url(@connection, host:, protocol: base.scheme, port: base.port, tab:)
  end
end
