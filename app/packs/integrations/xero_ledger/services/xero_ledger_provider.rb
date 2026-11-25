# The Xero connector for a fund's own books (openspec/changes/xero-fund-ledger-sync D1): a Fund's Xero
# organisation, synced both ways by account direction against the fund's ledger — From Xero accounts become
# one ledger journal per closed month (XeroLedgerInbound), To Xero accounts one Xero manual journal per closed
# month (XeroLedgerOutbound). Same Xero app, client, sign-in and simulator as the portfolio-company connector.
#
# Two modes, fixed when the connection is made (openspec/changes/xero-statements-funds D1):
#   ledger     — the fund's ledger is on: journals both ways (settings "books" absent, as on every older connection)
#   statements — the ledger is off but the fund has financial statements: From Xero accounts become fund-level
#                account entries under a mapping rule (XeroStatementsInbound); To Xero accounts post the rules'
#                monthly totals (XeroStatementsOutbound). Settings "books" => "statements".
class XeroLedgerProvider < XeroProvider
  SCOPES = "openid profile email accounting.reports.read accounting.settings.read accounting.transactions offline_access".freeze
  # Ledger-shaped starting data for a simulated organisation: [code, name, type, class, monthly amount]
  LEDGER_ACCOUNTS = [
    ["270", "Interest income", "OTHERINCOME", "REVENUE", 8_000], ["404", "Audit fees", "EXPENSE", "EXPENSE", 50_000],
    ["412", "Legal fees", "EXPENSE", "EXPENSE", 30_000], ["090", "Bank", "BANK", "ASSET", nil],
    ["300", "Partners' capital", "EQUITY", "EQUITY", nil], ["899", "CapHive clearing", "CURRLIAB", "LIABILITY", nil]
  ].freeze
  FIRST_PASS_MONTHS = 12
  NIGHTLY_MONTHS = 3
  STATEMENTS = "statements".freeze

  # xero-statements-funds D2 — a fund can connect when its ledger is on (ledger mode) or, with the ledger off, when its
  # financial statements are set up (statements mode)
  def self.fund_books?(fund)
    FundLedgerSetting.find_by(fund_id: fund.id)&.active? == true || FinancialStatementSetting.exists?(fund_id: fund.id)
  end

  # xero-statements-funds D1 — the connection books Xero as account entries (the fund's ledger was off at connect)
  def self.statements_books?(connection) = connection.settings_hash["books"] == STATEMENTS

  # D10 — a statements connection whose fund has since switched its ledger on stops until Xero is connected again
  def self.books_mismatch?(connection)
    statements_books?(connection) && FundLedgerSetting.find_by(fund_id: connection.owner_id)&.active? == true
  end

  def self.mismatch_message(connection)
    "#{connection.owner.name}'s ledger is on now, and this connection brings Xero in as account entries. " \
      "Disconnect it and connect Xero again from the Ledger tab to sync ledger journals."
  end

  def key = "xero_ledger"
  def label = "Xero · fund books"
  def description = "A fund's books both ways, by account"
  def owner_types = ["Fund"]
  def capabilities = %i[pull]
  def pass_interval = 24.hours

  # Mapping tab with ledger accounts and directions (xero-fund-ledger-sync ③), not KPIs
  def maps_ledger? = true

  def authorize_url(state:, redirect_uri: self.redirect_uri)
    "https://#{AUTHORIZE_HOST}/identity/connect/authorize?#{URI.encode_www_form(response_type: 'code', client_id:, redirect_uri:, scope: SCOPES, state:)}"
  end

  def simulated_connection_name = "Xero · fund books (simulated)"

  def simulated_consent_text
    { request: "CapHive is requesting access to your simulated Xero organisation's reports, chart of accounts and manual journals.",
      detail: "CapHive will read monthly figures and post one manual journal a month for the accounts you choose.",
      prompt: "Organisations this sign-in can see" }
  end

  def simulated_dynamic_seed(connection)
    today = Time.zone.today
    months = (1..4).map { |i| (today << i).beginning_of_month }
    rows = [{ "record_type" => "Organisation", "external_id" => connection.external_account_id,
              "fields" => { "Name" => connection.external_account_name.to_s, "BaseCurrency" => connection.owner.try(:currency).presence || "INR" } }]
    LEDGER_ACCOUNTS.each do |code, name, type, klass, base|
      rows << { "record_type" => "Account", "external_id" => Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "ledger-acct-#{connection.id}-#{code}"),
                "fields" => { "Code" => code, "Name" => name, "Type" => type, "Class" => klass } }
      next unless base

      months.each do |month|
        rows << { "record_type" => "MonthlyAmount", "fields" => { "AccountCode" => code, "Month" => month.strftime("%Y-%m"), "Amount" => base.to_s } }
      end
    end
    rows
  end

  def grant_for(grant, tenant, owner)
    simulated = grant.settings["simulated"] == true
    Grant.new(credentials: grant.credentials, expires_at: grant.expires_at, external_account_id: tenant["tenant_id"],
              external_account_name: tenant["name"], name: "Xero · #{owner.name}#{' (simulated)' if simulated}".truncate(100),
              settings: grant.settings.except("tenants").merge("xero_connection_id" => tenant["id"]).merge(books_setting(tenant, owner)))
  end

  # xero-statements-funds D1 — a new connection takes its mode from the fund now (ledger on → ledger, else
  # statements); a reconnect of the fund's live connection to the same organisation keeps the mode it has
  def books_setting(tenant, owner)
    return {} unless owner.is_a?(Fund)
    return {} if IntegrationConnection.not_disconnected.exists?(provider: key, owner_type: "Fund", owner_id: owner.id,
                                                                external_account_id: tenant["tenant_id"])
    return {} if FundLedgerSetting.find_by(fund_id: owner.id)&.active?

    { "books" => STATEMENTS }
  end

  # D9 — the months a pass looks at: the last closed months (12 on the first pass, then 3), never before the
  # ledger's go-live month nor the connection's from month
  def months_for(connection)
    return statements_months(connection) if self.class.statements_books?(connection)

    setting = FundLedgerSetting.find_by(fund_id: connection.owner_id)
    return [] unless setting&.active?

    back = connection.settings_hash["first_pass_done"] ? NIGHTLY_MONTHS : FIRST_PASS_MONTHS
    floor = [setting.go_live_date.beginning_of_month, connection.connected_at.to_date.beginning_of_month << FIRST_PASS_MONTHS].max
    (1..back).map { |i| (Time.zone.today << i).beginning_of_month }.select { |m| m >= floor }.sort
  end

  # xero-statements-funds D9 — the same window without a go-live: the last closed months (12 on the first pass,
  # then 3), never more than 12 months before the connection was made; none once the ledger is on (D10)
  def statements_months(connection)
    return [] if self.class.books_mismatch?(connection)

    back = connection.settings_hash["first_pass_done"] ? NIGHTLY_MONTHS : FIRST_PASS_MONTHS
    floor = connection.connected_at.to_date.beginning_of_month << FIRST_PASS_MONTHS
    (1..back).map { |i| (Time.zone.today << i).beginning_of_month }.select { |m| m >= floor }.sort
  end

  # ①② One pass: accounts seen, then From Xero months, then To Xero months. A failed month fails alone (D10).
  def sync_pass(connection, _run)
    # xero-statements-funds D10 — nothing moves once a statements connection's fund has its ledger on
    if self.class.books_mismatch?(connection)
      message = self.class.mismatch_message(connection)
      raise IntegrationProvider::Rejected.new(message.truncate(250), plain: message.truncate(255), counts: { read: 0, written: 0, skipped: 0, failed: 0 })
    end

    guard_day_limit!(connection)
    api = client(connection)
    accounts = api.accounts
    IntegrationAccountMapping.upsert_seen!(connection, accounts)
    months = months_for(connection)
    statements = self.class.statements_books?(connection)
    inbound = (statements ? XeroStatementsInbound : XeroLedgerInbound).new(connection, api, accounts).call(months)
    outbound = (statements ? XeroStatementsOutbound : XeroLedgerOutbound).new(connection, api, accounts).call(months)
    store_day_remaining(connection, api)
    # The 12-month look-back is spent only by a pass that had something mapped
    connection.update_columns(settings: connection.reload.settings_hash.merge("first_pass_done" => true), updated_at: Time.current) if IntegrationAccountMapping.mapped.where(integration_connection_id: connection.id).where.not(direction: nil).exists?
    counts = { read: months.size, written: inbound[:written] + outbound[:written], skipped: inbound[:skipped] + outbound[:skipped],
               failed: inbound[:failed] + outbound[:failed] }
    failures = inbound[:errors] + outbound[:errors]
    raise IntegrationProvider::Rejected.new(failures.join("; ").truncate(250), plain: failures.first.truncate(255), counts:) if failures.any?

    counts
  end
end
