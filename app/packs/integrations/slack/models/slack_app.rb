# A firm's own Slack app (openspec/changes/slack-firm-owned-app, design card ②, D1). Its keys sign the
# firm in to Slack and check every request Slack sends; the capture address (inbound_token) tells CapHive
# which firm a request is for before the signature is checked (D3). One per firm, always reached through
# current_user.entity or the token — never by id from a parameter.
# Worked examples H1–H3, H5, E1, E2, E5–E7, X1, X4.
class SlackApp < ApplicationRecord
  CLIENT_ID_FORMAT = /\A\d{1,19}\.\d{1,19}\z/
  SECRET_FORMAT = /\A[a-z0-9]{32}\z/
  # A burst of requests writes a check time at most once a minute (E7)
  CHECK_THROTTLE = 1.minute
  WHERE_IN_SLACK = "copy it from Basic Information › App Credentials in Slack.".freeze
  CHANNELS_FIRST = "Disconnect your Slack channels before switching to a different Slack app.".freeze

  audited except: %i[client_secret signing_secret]

  belongs_to :entity
  belongs_to :saved_by, class_name: "User", optional: true

  encrypts :client_secret, :signing_secret
  has_secure_token :inbound_token, length: 32
  attr_readonly :entity_id

  normalizes :client_id, :client_secret, :signing_secret, with: ->(value) { value.strip }

  validates :client_id, presence: { message: "Enter the app's Client ID" }, on: :keys
  validates :client_secret, presence: { message: "Enter the app's Client Secret" }, on: :keys
  validates :signing_secret, presence: { message: "Enter the app's Signing Secret" }, on: :keys
  # Each message names its field: the app shows error messages without the attribute name
  validates :client_id, format: { with: CLIENT_ID_FORMAT, message: "Client ID should be numbers with a dot, like 4829301746.7712093384 — #{WHERE_IN_SLACK}" },
                        length: { maximum: 40 }, allow_blank: true, on: :keys
  validates :client_secret, format: { with: SECRET_FORMAT, message: "Client Secret should be 32 letters and numbers — #{WHERE_IN_SLACK}" },
                            allow_blank: true, on: :keys
  validates :signing_secret, format: { with: SECRET_FORMAT, message: "Signing Secret should be 32 letters and numbers — #{WHERE_IN_SLACK}" },
                             allow_blank: true, on: :keys

  # H1 — the firm's app, created (with its address) the first time the page is opened; a second tab
  # racing the first finds the row the unique index kept
  def self.for_entity(entity)
    find_or_create_by!(entity_id: entity.id)
  rescue ActiveRecord::RecordNotUnique
    find_by!(entity_id: entity.id)
  end

  # ④ — the firm a request at /integrations/inbound/slack/:token is for
  def self.by_token(token)
    token.present? ? find_by(inbound_token: token.to_s) : nil
  end

  # The firm's app when its keys are saved (sign-in, catalogue); nil otherwise
  def self.ready_for(entity_id)
    where(entity_id:).where.not(saved_at: nil).first
  end

  def self.human_attribute_name(attr, options = {})
    { "client_id" => "Client ID", "client_secret" => "Client Secret", "signing_secret" => "Signing Secret" }[attr.to_s] || super
  end

  # Saved keys as stored (a form that failed its checks leaves unsaved values in memory)
  def keys_saved?
    attribute_in_database(:saved_at).present?
  end

  # The firm's Slack connections that use this app (simulated ones use CapHive's mock app)
  def live_connections
    IntegrationConnection.where(entity_id:, provider: "slack").not_disconnected.order(:connected_at, :id).reject(&:simulated?)
  end

  # H2, H3, E1, E2, X1, X4 — save the keys the admin pasted. Blank secrets keep the saved ones (E2).
  # Returns :saved (first save or another app), :replaced (secrets), :unchanged, or false with errors.
  def replace_keys!(attrs, user:)
    first = !keys_saved?
    new_id = attrs[:client_id].to_s.strip
    secrets = attrs.slice(:client_secret, :signing_secret).to_h.transform_values { |v| v.to_s.strip }.compact_blank
    other_app = !first && new_id.present? && new_id != client_id
    # X4 — another app while channels still use this one
    return refuse(CHANNELS_FIRST) if other_app && live_connections.any?
    # Another app's secrets are its own: both must be pasted again
    return refuse("Enter the new app's Client Secret and Signing Secret too.") if other_app && secrets.size < 2

    self.client_id = new_id if first || new_id.present?
    assign_attributes(secrets)
    changed_secrets = changed.intersect?(%w[client_secret signing_secret])
    return :unchanged unless first || other_app || changed_secrets
    return false unless valid?(:keys)

    clear_workspace if other_app # E1
    clear_checks if changed_secrets || other_app # H3
    assign_attributes(saved_by: user, saved_at: Time.current)
    save!(context: :keys)
    kind = first || other_app ? "integration.slack_app_saved" : "integration.slack_app_secrets_replaced"
    SecurityEvents.record(kind, user:, entity_id:, details: { "system" => "Slack", "account" => client_id })
    first || other_app ? :saved : :replaced
  end

  # E4 — disconnect the app's channels (each revokes at Slack), then delete the keys and the address.
  # @return [Integer] how many channels were disconnected
  def remove!(user)
    connections = live_connections
    connections.each { |connection| connection.disconnect!(user) }
    destroy!
    SecurityEvents.record("integration.slack_app_removed", user:, entity_id:,
                                                           details: { "system" => "Slack", "account" => "#{connections.size} channels disconnected" })
    connections.size
  end

  # Saving check (D8): derived from the two times
  def saving_check
    return :not_checked if last_verified_at.nil? && last_failed_at.nil?
    return :failing if last_failed_at && (last_verified_at.nil? || last_failed_at > last_verified_at)

    :working
  end

  # ④ — a request at this firm's address verified (:verified) or failed its signature (:failed).
  # update_column: no validation or audit per request; at most one write a minute (E7).
  def record_check!(kind)
    column = kind == :verified ? :last_verified_at : :last_failed_at
    stamp = public_send(column)
    return false if stamp && stamp > CHECK_THROTTLE.ago

    update_column(column, Time.current)
    true
  end

  # ③ D6 — the first successful connect fixes the firm's workspace; a conditional update, so two
  # first connects racing keep one. Returns true when the workspace is (now) this one.
  def fix_workspace!(team_id, team_name)
    self.class.where(id:, team_id: nil).update_all(team_id:, team_name:, updated_at: Time.current)
    reload
    self.team_id == team_id
  end

  # X7 — a connect that returned a different workspace than the fixed one
  def workspace_mismatch?(other_team_id)
    team_id.present? && other_team_id.present? && team_id != other_team_id
  end

  private

  def refuse(message)
    errors.add(:base, message)
    false
  end

  def clear_workspace
    self.team_id = nil
    self.team_name = nil
  end

  def clear_checks
    self.last_verified_at = nil
    self.last_failed_at = nil
  end
end
