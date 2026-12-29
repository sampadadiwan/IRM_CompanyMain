# One firm's authorised link to one account in another system (a Slack channel, a Salesforce org, a
# Xero organisation …). Holds the encrypted grant, the health status and the subscriptions; every
# connector shares this one table (design D1).
# Transitions into Needs reconnecting / Sync failing are conditional updates, so many failing calls
# alert once (D8, the ZohoSignConnection#mark_needs_reauth! pattern).
# openspec/changes/integration-connections — design card ③.
class IntegrationConnection < ApplicationRecord
  STATUSES = %w[connected sync_failing needs_reconnect paused disconnected].freeze
  DELIVERABLE = %w[connected sync_failing].freeze
  # User: a person's own account, where the connector accepts one (granola-notes-sync D4)
  OWNER_TYPES = %w[Entity Fund Investor User].freeze
  SYNC_FAILING_AFTER = 24.hours
  PASS_CLAIM_STALE_AFTER = 30.minutes

  audited except: %i[credentials]
  encrypts :credentials

  belongs_to :entity
  belongs_to :owner, polymorphic: true
  belongs_to :connected_by, class_name: "User", optional: true
  belongs_to :paused_by, class_name: "User", optional: true
  belongs_to :disconnected_by, class_name: "User", optional: true
  # Activity entries are read-only once finished (IntegrationSyncRun#readonly?), so they go with one
  # DELETE rather than per-row destroy; mappings and connect links have foreign keys to this row too
  has_many :integration_sync_runs, dependent: :delete_all
  has_many :integration_account_mappings, dependent: :delete_all
  has_many :integration_field_mappings, dependent: :delete_all
  has_many :integration_connect_links, dependent: :nullify
  has_many :integration_record_links, dependent: :destroy
  has_many :integration_review_items, dependent: :destroy
  has_many :integration_simulated_records, dependent: :delete_all
  has_many :integration_simulated_api_calls, dependent: :delete_all

  attr_readonly :entity_id, :owner_type, :owner_id, :provider

  validates :provider, presence: true, length: { maximum: 30 }
  validates :name, presence: true, length: { maximum: 100 }
  validates :status, inclusion: { in: STATUSES }
  validates :owner_type, inclusion: { in: OWNER_TYPES }
  validates :external_account_id, length: { maximum: 100 }
  validates :external_account_name, :last_error, length: { maximum: 255 }
  validate :owner_in_same_entity
  validate :owner_type_accepted_by_provider, on: :create

  scope :deliverable, -> { where(status: DELIVERABLE) }
  scope :not_disconnected, -> { where.not(status: "disconnected") }

  # H2 — Happy path: a sign-in creates a Connected connection, recorded as a security event
  def self.create_from_grant!(entity:, owner:, provider:, grant:, user:)
    connection = create!(entity:, owner:, provider: provider.key, name: grant.name, status: "connected",
                         inbound_account_key: provider.inbound_account_key(grant),
                         external_account_id: grant.external_account_id, external_account_name: grant.external_account_name,
                         credentials: grant.credentials.to_json, token_expires_at: grant.expires_at,
                         settings: grant.settings, subscribed_events: provider.default_subscriptions, connected_by: user,
                         connected_at: Time.current)
    IntegrationSimulatedRecord.seed!(connection) if connection.simulated? # simulated-systems H1
    details = { "system" => provider.label, "account" => connection.name }
    details["simulated"] = "yes" if connection.simulated? # H20
    # xero-connector security item 20 — a founder connected through a link (the user is the admin who sent it)
    details["via"] = "connect link" if connection.settings_hash["connected_via_link"].present?
    SecurityEvents.record("integration.connected", user:, entity_id: entity.id, details:)
    connection
  end

  # The connector class for this row (design card ①). Named `connector` so it doesn't shadow the
  # `provider` column, which stays the plain registry key.
  def connector
    IntegrationProviders.fetch(provider)
  end

  # A simulated connection runs the real connector; its HTTP goes to the vendor's mock
  # (integration-simulated-systems D1/D2)
  def simulated?
    settings_hash["simulated"] == true
  end

  def provider_label
    connector.label
  rescue IntegrationProviders::Unknown
    provider.to_s.titleize
  end

  # What the CRM calls a deal ("opportunity", HubSpot "deal") and an LP's record, for alerts and tabs
  # (crm-connectors-hubspot-dynamics ①)
  def deal_word
    connector.deal_word
  rescue IntegrationProviders::Unknown
    "opportunity"
  end

  def credentials_hash
    credentials.present? ? JSON.parse(credentials) : {}
  end

  def settings_hash
    settings.is_a?(Hash) ? settings : {}
  end

  def subscribed_events_list
    Array(subscribed_events)
  end

  def subscribed_to?(event_key)
    subscribed_events_list.include?(event_key.to_s)
  end

  def deliverable?
    status.in?(DELIVERABLE)
  end

  # slack-capture D9 — off until an admin switches it on; the kinds default to all the catalogue's
  def capture_enabled?
    settings_hash["capture_enabled"] == true
  end

  def capture_kinds
    kinds = settings_hash["capture_kinds"]
    kinds.is_a?(Array) ? kinds & IntegrationCaptureKinds.keys : IntegrationCaptureKinds.keys
  end

  def disconnected? = status == "disconnected"
  def paused? = status == "paused"
  def needs_reconnect? = status == "needs_reconnect"
  def sync_failing? = status == "sync_failing"

  # Reconnect is offered when access was refused or the connection keeps failing
  # webhook-out-v2 H1 — the funds a notification connection is limited to; empty = every fund
  def fund_ids = Array(settings_hash["fund_ids"]).map(&:to_i).select(&:positive?)

  def sends_for_fund?(fund_id)
    ids = fund_ids
    ids.empty? || !connector.fund_filter? || ids.include?(fund_id.to_i)
  end

  # integration-entitlements D2 — a real connection runs only while its connector is enabled for the firm;
  # simulated ones always may
  def provider_enabled?
    simulated? || IntegrationProviders.enabled?(entity, provider)
  end

  def reconnectable?
    status.in?(%w[needs_reconnect sync_failing])
  end

  def needs_attention?
    status.in?(%w[needs_reconnect sync_failing])
  end

  # crm-connectors-hubspot-dynamics S6, X16 — a sign-in to another portal / org can't take over this connection
  class WrongAccount < IntegrationProvider::Rejected; end

  # H6 — Happy path: reconnect keeps the row (events, history) and replaces the grant
  def reconnect!(grant, user)
    if connector.same_account_on_reconnect? && external_account_id.present? && grant.external_account_id.to_s != external_account_id
      raise WrongAccount.new("reconnect to another account",
                             plain: "That sign-in is for a different #{provider_label} account (#{grant.external_account_name}). " \
                                    "Sign in to #{external_account_name} to reconnect.")
    end

    with_lock do
      update!(credentials: grant.credentials.to_json, token_expires_at: grant.expires_at,
              settings: settings_hash.merge(grant.settings), external_account_name: grant.external_account_name,
              inbound_account_key: connector.inbound_account_key(grant) || inbound_account_key,
              status: "connected", first_failed_at: nil, last_error: nil, paused_by: nil, paused_at: nil)
    end
    SecurityEvents.record("integration.reconnected", user:, entity_id:,
                                                     details: { "system" => provider_label, "account" => name })
    self
  end

  # H4 — Happy path: pause is a person's choice, never a failure's
  def pause!(user)
    transitioned = self.class.where(id:, status: %w[connected sync_failing needs_reconnect])
                       .update_all(status: "paused", paused_by_id: user.id, paused_at: Time.current, updated_at: Time.current) == 1
    reload
    transitioned
  end

  def resume!(_user)
    transitioned = self.class.where(id:, status: "paused")
                       .update_all(status: "connected", first_failed_at: nil, last_error: nil, updated_at: Time.current) == 1
    reload
    transitioned
  end

  # H5 — Happy path: revoke at the other system first (outside any transaction), then wipe the grant.
  # E5 — Edge case: a revoke that fails never blocks the disconnect.
  def disconnect!(user)
    return self if disconnected?

    begin
      connector.revoke(self)
    rescue IntegrationProvider::Error, IntegrationProviders::Unknown, Faraday::Error => e
      Rails.logger.warn("[integrations] revoke failed connection=#{id} provider=#{provider} error=#{e.class}")
    end
    update!(credentials: nil, status: "disconnected", disconnected_by: user, disconnected_at: Time.current, sync_started_at: nil)
    SecurityEvents.record("integration.disconnected", user:, entity_id:,
                                                      details: { "system" => provider_label, "account" => name })
    self
  end

  # X2 — Error case: the other system refused CapHive's access. Only the call that moved the row
  # alerts (E6 — one alert per transition).
  def mark_needs_reconnect!(reason)
    transitioned = self.class.where(id:, status: DELIVERABLE)
                       .update_all(status: "needs_reconnect", last_error: reason.to_s.truncate(255), updated_at: Time.current) == 1
    reload
    notify_admins(:needs_reconnect) if transitioned
    transitioned
  end

  # E7 — Edge case: no success for 24 hours since the first failure → Sync failing, one alert
  def mark_sync_failing!
    transitioned = self.class.where(id:, status: "connected").where(first_failed_at: ...SYNC_FAILING_AFTER.ago)
                       .update_all(status: "sync_failing", updated_at: Time.current) == 1
    reload
    notify_admins(:sync_failing) if transitioned
    transitioned
  end

  # E8 — Edge case: any success clears the failure clock and recovers silently
  def record_success!
    now = Time.current
    self.class.where(id:).update_all(last_success_at: now, first_failed_at: nil, last_error: nil, updated_at: now)
    self.class.where(id:, status: "sync_failing").update_all(status: "connected", updated_at: now)
    reload
  end

  def record_failure!(reason)
    now = Time.current
    self.class.where(id:, first_failed_at: nil).update_all(first_failed_at: now)
    self.class.where(id:).update_all(last_error: reason.to_s.truncate(255), updated_at: now)
    reload
    mark_sync_failing!
  end

  # D9 — single-flight claim for pull passes; stale after 30 minutes
  def claim_pass!
    now = Time.current
    self.class.where(id:).where("sync_started_at IS NULL OR sync_started_at < ?", PASS_CLAIM_STALE_AFTER.ago)
        .update_all(sync_started_at: now, last_pass_started_at: now) == 1
  end

  def release_pass!
    self.class.where(id:).update_all(sync_started_at: nil)
  end

  # salesforce-connector H13 — one alert per fetch that adds items to review
  def notify_new_items!(count)
    notify_admins(:new_items, count:)
  end

  # plaid-bank-feed E20 — once per consent end date (the caller records which date it warned for)
  def notify_consent_expiring!(expires_on)
    notify_admins(:consent_expiring, expires_on: expires_on.iso8601)
  end

  # plaid-bank-feed E22 — once per withdrawn deposit (its withdrawn_at is set only once)
  def notify_deposit_withdrawn!(payment_id)
    notify_admins(:deposit_withdrawn, payment_id:)
  end

  # salesforce-two-way-sync E1 — one alert per pass that unmatched Accounts gone from the other system
  def notify_accounts_gone!(count)
    notify_admins(:accounts_gone, count:)
  end

  private

  # The firm's company admins; for a person's own connection, that person alone (granola-notes-sync E20)
  def notify_admins(kind, **extra)
    recipients = owner_type == "User" ? entity.employees.active.where(id: owner_id) : entity.employees.active.company_admins
    IntegrationConnectionNotifier.with(record: self, entity_id:, kind: kind.to_s, **extra).deliver(recipients) if recipients.exists?
  end

  # E35 — Edge case: the owner must belong to this entity
  # Checked when it is set, not on later saves: a person can move to another firm, and their old connection must still
  # disconnect (granola-notes-sync E23)
  def owner_in_same_entity
    return if owner.nil? || entity_id.nil?
    return unless new_record? || owner_id_changed? || owner_type_changed? || entity_id_changed?

    owner_entity_id = owner.is_a?(Entity) ? owner.id : owner.try(:entity_id)
    errors.add(:owner, "must belong to the same firm") unless owner_entity_id == entity_id
  end

  # E34 — Edge case: the connector decides which owner kinds it accepts
  def owner_type_accepted_by_provider
    return if provider.blank? || owner_type.blank?

    errors.add(:owner, "is not supported by this system") unless connector.owner_types.include?(owner_type)
  rescue IntegrationProviders::Unknown
    errors.add(:provider, "is not a known system")
  end
end
