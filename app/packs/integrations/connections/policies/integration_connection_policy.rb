# Who may see and manage integration connections (design card ③, D12).
# - Every connection action: company admin of the record's own entity (exact match, not a group
#   parent: firm credentials are not shared across a group), with Integrations switched on.
# - Connect / reconnect also need a real session: not while CapHive support is signed in as the user,
#   because a grant made then outlives the support access (ApiTokenPolicy M6 rule).
# - The Integrations page itself also opens for firms that only use market data, showing only the
#   built-in data feeds section (D15).
# - A connection can belong to a person (granola-notes-sync D4). That person manages it without being a company admin,
#   and only they may put a new key in it; company admins see it and can sync, pause and disconnect it. Everyone else
#   never finds it.
# Worked examples X3–X7, E11, E41; granola-notes-sync H1, X13, X14.
class IntegrationConnectionPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      return scope.none unless IntegrationConnectionPolicy.integrations_on?(user)

      firm = scope.where(entity_id: user.entity_id)
      return firm if IntegrationConnectionPolicy.admin?(user)

      user.curr_role_investor? ? scope.none : firm.where(owner_type: "User", owner_id: user.id)
    end
  end

  MARKET_DATA_FLAGS = %i[enable_market_rates enable_market_prices enable_derivatives].freeze

  def self.admin?(user)
    user.has_cached_role?(:company_admin)
  end

  def self.integrations_on?(user)
    user.entity&.permissions&.enable_integrations?
  end

  def self.admin_with_integrations?(user)
    admin?(user) && integrations_on?(user)
  end

  def self.market_data_on?(user)
    perms = user.entity&.permissions
    perms.present? && MARKET_DATA_FLAGS.any? { |flag| perms.public_send(:"#{flag}?") }
  end

  # X3 — the page: connections firms, or market-data-only firms (E41, feeds section only)
  def index?
    self.class.admin?(user) && (self.class.integrations_on?(user) || self.class.market_data_on?(user))
  end

  # Connections, the catalogue and every connection action need Integrations switched on
  # integration-entitlements H2, X1 — a company admin of a firm with Integrations on; not support signed in as them
  def request_enable?
    self.class.admin_with_integrations?(user) && user.support_user_id.blank?
  end

  def connections?
    self.class.admin_with_integrations?(user)
  end

  def show?
    own_record? && (connections? || (own_connection? && self.class.integrations_on?(user)))
  end

  # Everything that changes a connection's set-up (events, matches, mappings, …): company admins only. Those screens list
  # the whole firm's records, so having a connection of one's own never opens them (granola-notes-sync X14)
  def update?
    connections? && own_record? && !record.disconnected?
  end

  # What a person may do with their own connection as well: pause, resume, disconnect, sync now
  def manage?
    show? && !record.disconnected?
  end

  def pause?
    manage?
  end

  def resume?
    manage?
  end

  def destroy?
    manage?
  end

  # A test message needs a connection that can receive messages and is healthy enough to try
  def test_message?
    # integration-entitlements — nothing is sent for a connector switched off for the firm (simulated ones still are)
    update? && record.deliverable? && record.provider_enabled? && record.connector.test_message?
  end

  # salesforce-connector E3 — fetch now, for connectors that read from another system
  def sync_now?
    # integration-entitlements — nothing is fetched for a connector switched off for the firm
    manage? && record.deliverable? && record.provider_enabled? && record.connector.pull?
  end

  # salesforce-connector ②⑦ — Matches and Review tabs (view); changes need update? (X8)
  def matches?
    show? && record.connector.matching?
  end

  # xero-connector ⑤ — the Mapping tab (viewing); changes need update?
  def mapping?
    show? && record.connector.maps_accounts?
  end

  def review?
    matches?
  end

  # integration-usability H1, H2, X1 — send failed deliveries again: a company admin, a connection that can
  # receive (not paused, not needing reconnecting)
  def retry_run?
    update? && record.deliverable? && record.connector.push_events?
  end

  def retry_failed?
    retry_run?
  end

  # integration-instant-sync — the tab for connectors that take pushes; turning it on issues a credential, so the
  # firm's own admin (never support signed in as them)
  def push_tab?
    update? && record.connector.push_sync?
  end

  def push_enable?
    push_tab? && user.support_user_id.blank?
  end

  def push_disable?
    push_tab?
  end

  # webhook-out-v2 H2 — same rule as Retry
  def replay?
    retry_run?
  end

  # salesforce-two-way-sync E3 — the "Put right edits" switch
  def correct_edits?
    update? && record.connector.read_back?
  end

  # xero-fund-ledger-sync H5 — the Reconcile tab of a fund's Xero (reads both sides; no change)
  def reconcile?
    show? && record.connector.try(:maps_ledger?) == true && !record.disconnected?
  end

  # salesforce-connector H11 — send every matched record's figures now
  def send_all?
    update? && record.deliverable? && record.connector.send_all?
  end

  # document-storage-sync ② — the Storage tab (view), and choosing the folder and kinds (a live connection)
  def storage?
    show? && record.connector.try(:document_storage?) == true
  end

  def configure_storage?
    storage? && update?
  end

  # Activity and Events tabs: read on any own connection, including disconnected ones (history kept)
  def activity?
    show?
  end

  def events?
    show?
  end

  # D14 — the investor-details setting exists for connectors that receive payment events
  def investor_details?
    update? && record.connector.investor_details_opt_in?
  end

  # X17 — switching it on is a real admin's choice, never support's (they may still switch it off)
  def configure_investor_details?
    investor_details? && user.support_user_id.blank?
  end

  # slack-capture H4, E9, X13 — the Capture switch: company admin, a connector that captures, and a
  # connection that has granted what capture needs (refused at the endpoint too, item 16)
  def capture?
    update? && record.connector.capture?
  end

  def capture_tab?
    show? && record.connector.capture?
  end

  def configure_capture?
    capture? && record.connector.capture_ready?(record)
  end

  # xero-connector X2, X4, X5 — send a portfolio company's founder a connect link, or connect it directly:
  # a company admin of the company's firm, Integrations on, never while support is signed in as the admin
  # integration-portfolio-scale H5, X4 — connect links to many portfolio companies (each company is checked when sent)
  def send_bulk_links?
    connect?
  end

  def send_connect_link?
    connect? && record.is_a?(Investor) && record.entity_id == user.entity_id && record.category == "Portfolio Company"
  end

  # xero-fund-ledger-sync H1, E1, X4 — connect a fund's own books: a company admin of the fund's firm,
  # Integrations on, the fund's ledger on, never while support is signed in as the admin
  # xero-statements-funds H1, E1 — or, with the ledger off, a fund whose financial statements are set up (statements mode)
  def connect_fund_books?
    connect? && record.is_a?(Fund) && record.entity_id == user.entity_id && XeroLedgerProvider.fund_books?(record)
  end

  # plaid-bank-feed H1, E1, X1, X2, S1, S3 — connect a fund's bank feed: a company admin of the fund's firm, Integrations on,
  # never while support is signed in as the admin, and only a USD fund (A3). Plaid's per-firm switch and the region's
  # credentials are checked by the controller (they decide the message, not who may)
  def connect_bank_feed?
    connect? && record.is_a?(Fund) && record.entity_id == user.entity_id && PlaidProvider.fund_owner?(record)
  end

  # plaid-bank-feed H3, E20 — sign in to the bank again: when it is broken, or (Plaid's update mode) before the bank's
  # consent ends, so the feed never stops
  def reconnect_bank_feed?
    connect? && own_record? && record.provider == "plaid" && (record.reconnectable? || PlaidProvider.consent_ending?(record))
  end

  # X6 — Error case: no new grants while support is signed in as the user
  def connect?
    connections? && user.support_user_id.blank?
  end

  # X13 — a person's key is replaced by that person only
  def reconnect?
    allowed = record.owner_type == "User" ? own_connection? && connect_personal? : connect?
    allowed && own_record? && record.reconnectable?
  end

  # granola-notes-sync H1 — connect an account of one's own: someone working at the firm (not an investor, nor an
  # advisor visiting it), Integrations on, never while CapHive support is signed in as them
  def connect_personal?
    self.class.integrations_on?(user).present? && user.active && !user.curr_role_investor? && !user.investor_advisor? &&
      user.support_user_id.blank?
  end

  # integration-webhook-out H1, X4, X5 — add a webhook endpoint (a form, not a sign-in): it creates a
  # credential, so never while support is signed in as the admin
  def add_endpoint?
    connect?
  end

  # H4, X9 — rotating issues a new credential: the firm's own admin, a form-connected endpoint
  def rotate_secret?
    connect? && own_record? && !record.disconnected? && record.connector.signs_messages?
  end

  private

  def own_connection?
    record.is_a?(IntegrationConnection) && record.owner_type == "User" && record.owner_id == user.id && !user.curr_role_investor?
  end

  def own_record?
    record.is_a?(IntegrationConnection) && record.entity_id == user.entity_id
  end
end
