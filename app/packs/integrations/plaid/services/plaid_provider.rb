# The Plaid bank feed connector (openspec/changes/plaid-bank-feed, design ②, D1): a USD fund's own bank login, read
# through Plaid, owned by the Fund like Xero fund books. The Integrations framework gives it health, Activity, Pause,
# Reconnect, Disconnect, the per-firm switch and the simulator; this class adds Plaid's sign-in (Link, D2), its pass
# (PlaidFeedSync, ④) and its revoke.
# - Connect (H1, E4, E6, E41, X4): Link's public token → access token → the item's accounts → one connection per item,
#   refused when any chosen account (same bank, same last four digits) already feeds a fund in the firm: each fund has
#   its own bank account, and one account never feeds two funds.
# - Reconnect (H3): Plaid's update mode repairs the same item; item/get proves it works before the status is cleared.
# - Credentials (D10): one Plaid app per region (integrations.plaid.{client_id, secret, environment}); a simulated
#   connection uses the in-process mock and needs none.
class PlaidProvider < IntegrationProvider
  SIMULATED_INSTITUTION = "ins_56".freeze
  # E4 — the same bank accounts are already connected in the firm (plain words name the fund)
  class AlreadyConnected < IntegrationProvider::Rejected; end
  DAYS_REQUESTED = 90

  cattr_accessor :test_credentials

  def key = "plaid"
  def label = "Plaid · bank feed"
  def vendor_name = "Plaid"
  def organisation_word = "bank login"
  def description = "A US fund's bank deposits, read as they land and matched to its capital calls"
  def capabilities = %i[pull]
  def owner_types = ["Fund"]
  # A safety net: Plaid's messages start reads within a minute (D3, A6)
  def pass_interval = 6.hours
  def same_account_on_reconnect? = true
  def link_sign_in? = true
  def configured? = client_id.present? && secret.present?
  def fund_connect_hint = "Connect from a USD fund's capital call: Reconciliation tab › Bank feed"
  def fund_belongs_text = "Each USD fund (from a capital call's Reconciliation tab)"
  def help_text = "Reads the fund's posted deposits only — never money going out, pending items or investors' own accounts."

  # Plaid's sign-in is Link (a popup), never the OAuth redirect (D2)
  def authorize_host = "cdn.plaid.com"
  def authorize_url(**) = raise(ActiveRecord::RecordNotFound, "Plaid connects through Plaid Link")
  def exchange_code(**) = raise(IntegrationProvider::Rejected.new("no OAuth sign-in", plain: "Plaid connects through Plaid Link"))
  def exchange_code_for(**) = exchange_code

  # Webhooks are routed to the connection by item id (D3)
  def inbound_account_key(grant) = grant.settings&.dig("item_id")

  # E20 — the bank's consent to Plaid ends within 7 days (PlaidFeedSync records the date on each read)
  def self.consent_ending?(connection)
    at = connection.settings_hash["consent_expires_at"].presence
    at.present? && Time.zone.parse(at.to_s) <= PlaidFeedSync::CONSENT_WARN_WITHIN.from_now
  end

  # D6 — the fund's bank feeds for the funds pack (BankFeedReconcile.feeds_for): one per connection not disconnected
  def self.feeds_for(fund)
    IntegrationConnection.where(entity_id: fund.entity_id, provider: "plaid", owner: fund).not_disconnected.order(:id).map do |c|
      BankFeedReconcile::Feed.new(connection_id: c.id, label: "Bank feed · #{c.external_account_name}",
                                  institution_name: c.settings_hash["institution_name"].to_s,
                                  working: c.deliverable? && c.provider_enabled? && c.entity.permissions.enable_integrations?)
    end
  end

  # E1, A3 — only a USD fund can have a bank feed
  def self.fund_owner?(fund) = fund.currency.to_s.upcase == "USD"

  def self.webhook_url
    "#{ENV.fetch('BASE_URL', 'http://localhost:3000').chomp('/')}/integrations/plaid/webhook"
  end

  # The client for a connection (its HTTP: Plaid, or the mock when simulated) or for a simulated sign-in
  def client(connection = nil, simulated: false, entity_id: nil)
    simulated ||= connection&.simulated?
    http = if connection then http_for(connection)
           elsif simulated then http_for_simulated_signin(entity_id)
           else real_http
           end
    PlaidClient.new(http:, base_url: simulated ? PlaidClient::SIMULATED_URL : PlaidClient::HOSTS.fetch(environment, PlaidClient::HOSTS["sandbox"]),
                    client_id: simulated ? PlaidMockApi::CLIENT_ID : client_id, secret: simulated ? PlaidMockApi::SECRET : secret)
  end

  # E8 — a Link token for a new connection (or, with a connection, for update mode) — client user id is "u<id>", no PII
  def link_token(user:, connection: nil, simulated: false)
    api = client(connection, simulated:, entity_id: user.entity_id)
    api.link_token_create(client_user_id: "u#{user.id}", webhook: self.class.webhook_url,
                          access_token: connection&.credentials_hash&.dig("access_token"), days_requested: DAYS_REQUESTED)["link_token"]
  end

  # H1 — the simulated Link: Plaid's sandbox token for the chosen test bank (X4: the failing one)
  def simulated_public_token(entity_id:, institution_id:)
    client(simulated: true, entity_id:).sandbox_public_token_create(institution_id:, webhook: self.class.webhook_url)["public_token"]
  end

  # H1, E4, E6, X4 — exchange Link's public token and connect the fund. account_ids: the accounts chosen in Link
  # (all of the item's deposit accounts when blank). Raises IntegrationOrganisationChoice::Taken (E4) or Rejected (X4).
  def connect!(fund:, public_token:, user:, institution_name: nil, account_ids: nil, account_masks: nil, simulated: false)
    api = client(simulated:, entity_id: fund.entity_id)
    exchange = api.exchange_public_token(public_token.to_s)
    token = exchange.fetch("access_token")
    answer = api.accounts_get(token)
    accounts = chosen_accounts(answer["accounts"], account_ids, account_masks)
    raise IntegrationProvider::Rejected.new("no deposit account", plain: "Choose at least one checking or savings account") if accounts.empty?

    grant = build_grant(token:, item_id: exchange.fetch("item_id"), institution_id: answer.dig("item", "institution_id"),
                        institution_name: institution_name.presence || "Bank", accounts:, simulated:)
    # E41 — each bank account feeds one fund: refuse when any chosen account is already connected in the firm
    taken, mask = taken_account(fund.entity_id, grant.settings["institution_id"], accounts.map { |a| a["mask"].to_s })
    refuse_taken!(api, token, "#{grant.settings['institution_name']} ****#{mask}", taken) if taken
    connection = IntegrationOrganisationChoice.connect!(provider: self, grant:, owner: fund, user:,
                                                        tenant: { "tenant_id" => grant.external_account_id, "name" => grant.name })
    # H1 — the first read (90 days) starts at once
    IntegrationPassJob.perform_later(connection.id, "manual", user&.id)
    connection
  rescue IntegrationOrganisationChoice::Taken
    # E4 — the same set of accounts (a race past the check above): the same refusal, naming the fund that has them
    taken = IntegrationConnection.where(entity_id: fund.entity_id, provider: key, external_account_id: grant.external_account_id)
                                 .not_disconnected.first
    refuse_taken!(api, token, grant.external_account_name, taken)
  end

  # E4, E41 — the live connection in the firm that already reads one of these accounts (same bank, same last four
  # digits), and that account's mask; nil when all are free. A firm has a handful of bank feeds, so they are read in Ruby.
  def taken_account(entity_id, institution_id, masks, except: nil)
    IntegrationConnection.where(entity_id:, provider: key).not_disconnected.where.not(id: except).order(:id).each do |connection|
      settings = connection.settings_hash
      # A different bank's ****4521 is a different account
      next unless settings["institution_id"].to_s == institution_id.to_s

      # The first of the new accounts this connection already reads
      mask = masks.find { |m| Array(settings["accounts"]).any? { |a| a["mask"].to_s == m } }
      return [connection, mask] if mask
    end
    nil
  end

  # IntegrationOrganisationChoice.connect! asks the provider for the grant of the chosen "tenant" — here it is the grant
  def grant_for(grant, _tenant, _owner) = grant

  # H3 — Plaid's update mode repaired the item: the stored token works again. item/get raises Refused if it doesn't.
  def reconnect_with!(connection, user:)
    client(connection).item_get(connection.credentials_hash["access_token"])
    grant = Grant.new(credentials: connection.credentials_hash, expires_at: nil, external_account_id: connection.external_account_id,
                      external_account_name: connection.external_account_name, name: connection.name,
                      # E20 — a fresh sign-in renews the bank's consent: the next read records the new end date
                      settings: { "consent_expires_at" => nil, "consent_warned_for" => nil })
    connection.reconnect!(grant, user)
    IntegrationPassJob.perform_later(connection.id, "manual", user&.id)
    connection
  end

  # H7 — Disconnect asks Plaid to forget the item; IntegrationConnection#disconnect! swallows errors (E23)
  def revoke(connection)
    token = connection.credentials_hash["access_token"]
    client(connection).item_remove(token) if token.present?
    true
  end

  # ④ — one read of the feed
  def sync_pass(connection, run) = PlaidFeedSync.new(connection, run, client(connection)).call

  # IntegrationSimulation (rake / Simulators page): a simulated bank login through the same sandbox token flow (D2)
  def simulated_form_grant(owner)
    api = client(simulated: true, entity_id: owner.entity_id)
    public_token = api.sandbox_public_token_create(institution_id: SIMULATED_INSTITUTION, webhook: self.class.webhook_url)["public_token"]
    exchange = api.exchange_public_token(public_token)
    answer = api.accounts_get(exchange["access_token"])
    # E42 — each fund gets its own account: the first simulated account no fund in the firm reads yet
    mask = free_simulated_mask(owner.entity_id) ||
           raise(IntegrationSimulation::Error, "Every simulated Chase account is already connected in this firm")
    grant = build_grant(token: exchange["access_token"], item_id: exchange["item_id"], institution_id: SIMULATED_INSTITUTION,
                        institution_name: "Chase", accounts: chosen_accounts(answer["accounts"], nil, [mask]), simulated: true)
    [grant, nil]
  end

  # E42 — the first of the simulated bank's accounts that no live connection in the firm reads (nil when all are taken)
  def free_simulated_mask(entity_id)
    PlaidMockApi::ACCOUNTS.map(&:first).find { |mask| taken_account(entity_id, SIMULATED_INSTITUTION, [mask]).nil? }
  end

  # The simulated accounts already connected in the firm: mask → the fund that reads it (for CapHive's copy of Link)
  def simulated_accounts_taken(entity_id)
    PlaidMockApi::ACCOUNTS.map(&:first).filter_map do |mask|
      connection, = taken_account(entity_id, SIMULATED_INSTITUTION, [mask])
      [mask, connection.owner&.name] if connection
    end.to_h
  end

  def simulated_connection_name = "Chase · ****#{PlaidMockApi::ACCOUNTS.first.first} (simulated)"

  def environment = (test_value(:environment) || Rails.application.credentials.dig(:integrations, :plaid, :environment)).to_s.presence || "sandbox"

  private

  # E4, E41 — the new item would be left dangling at Plaid: remove it before saying no, and name the fund that has the account
  def refuse_taken!(api, token, account_name, taken)
    begin
      api.item_remove(token) if token
    rescue IntegrationProvider::Error
      nil
    end
    raise AlreadyConnected.new("already connected",
                               plain: "#{account_name} is already connected to #{taken&.owner&.name || 'another fund'}. Each bank account can feed one fund only.")
  end

  # Deposit accounts only (checking, savings, money market…), narrowed to the ones chosen in Link (by id), or on the
  # simulated page (by mask); none chosen = all of the item's deposit accounts
  def chosen_accounts(accounts, account_ids, account_masks = nil)
    deposit = Array(accounts).select { |a| a["type"].to_s == "depository" }
    ids = Array(account_ids).map(&:to_s).compact_blank
    masks = Array(account_masks).map(&:to_s).compact_blank
    return deposit.select { |a| ids.include?(a["account_id"].to_s) } if ids.any?
    return deposit.select { |a| masks.include?(a["mask"].to_s) } if masks.any?

    deposit
  end

  # One connection per item (A11). external_account_id fingerprints the bank and its account masks, so the same bank
  # accounts can't be connected twice in the firm even through a new Plaid item (E4).
  def build_grant(token:, item_id:, institution_id:, institution_name:, accounts:, simulated:)
    masks = accounts.map { |a| a["mask"].to_s }.sort
    fingerprint = "plaid:#{Digest::SHA256.hexdigest("#{institution_id}|#{masks.join(',')}")[0, 40]}"
    bank = institution_name.to_s.squish.first(60)
    name = "#{bank} · #{masks.map { |m| "****#{m}" }.join(', ')}#{' (simulated)' if simulated}".first(100)
    settings = { "item_id" => item_id, "institution_id" => institution_id, "institution_name" => bank,
                 "accounts" => accounts.map { |a| { "id" => a["account_id"], "mask" => a["mask"], "name" => a["name"].to_s.first(80), "subtype" => a["subtype"] } } }
    settings["simulated"] = true if simulated
    credentials = { "access_token" => token }
    # The mock's fixed app keys (not secrets): contracts.yml fills {{credentials.client_id}} / {{credentials.secret}}
    # from a simulated connection, and from the sandbox credentials in a live check
    if simulated
      credentials["client_id"] = PlaidMockApi::CLIENT_ID
      credentials["secret"] = PlaidMockApi::SECRET
    end
    Grant.new(credentials:, expires_at: nil, external_account_id: fingerprint,
              external_account_name: name.delete_suffix(" (simulated)"), name:, settings:)
  end

  def client_id = test_value(:client_id) || Rails.application.credentials.dig(:integrations, :plaid, :client_id)
  def secret = test_value(:secret) || Rails.application.credentials.dig(:integrations, :plaid, :secret)
  def test_value(key) = Rails.env.test? ? test_credentials&.dig(key) : nil
end
