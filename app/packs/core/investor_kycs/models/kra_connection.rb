# A fund's own login at CVL KRA, managed by CapHive admins in Admin › KRA connections. While it is usable the
# fund's KRA lookups go to CVL (Kra::Cvl::Gateway); otherwise the fund has no KRA lookups.
#
# openspec/changes/archive/2026-12-24-kra-direct-cvl/specs/kyc/kra-connection/spec.md
class KraConnection < ApplicationRecord
  include WithServerIp

  ENVIRONMENTS = %w[live uat].freeze
  STATUSES = %w[untested connected failed].freeze
  ENVIRONMENT_LABELS = { "live" => "Live", "uat" => "UAT (testing)" }.freeze
  STATUS_LABELS = { "untested" => "Not tested", "connected" => "Connected", "failed" => "Failed" }.freeze
  SECRET_ATTRIBUTES = %w[password api_key aes_key token].freeze
  # What a login is made of
  LOGIN_ATTRIBUTES = %w[environment username pos_code password api_key aes_key].freeze
  # A change to any of them makes the last test meaningless: CVL whitelists the server's IP on the login
  TESTED_ATTRIBUTES = (LOGIN_ATTRIBUTES + %w[server_ip]).freeze

  belongs_to :entity
  # Security item 11: who changed a fund's connection, and when, without the secrets or the daily token
  audited except: %i[password api_key aes_key token token_expires_at setup_alerted_on]
  encrypts :password
  encrypts :api_key
  encrypts :aes_key
  encrypts :token

  attr_readonly :entity_id

  validates :environment, inclusion: { in: ENVIRONMENTS }
  validates :status, inclusion: { in: STATUSES }
  validates :username, presence: true, length: { maximum: 100 }
  validates :pos_code, presence: true, length: { maximum: 50 }
  validates :password, :api_key, :aes_key, presence: true
  validates :entity_id, uniqueness: { message: "This entity already has a KRA connection" }
  validate :india_region_only
  validate :aes_key_usable

  # E3
  before_save :reset_when_login_changes
  after_commit :record_security_event

  # E2: a blank secret on edit keeps the saved one - the form never shows it back
  %i[password api_key aes_key].each do |name|
    define_method(:"#{name}=") do |value|
      super(value.is_a?(String) ? value.strip : value) if value.present? || new_record?
    end
  end

  ENVIRONMENTS.each { |env| define_method(:"#{env}?") { environment == env } }
  STATUSES.each { |st| define_method(:"#{st}?") { status == st } }

  def self.india_region?
    CkycConnection.india_region?
  end

  # E5: a UAT login counts only on staging, never in production
  def self.uat_allowed?
    ENV["KRA_ALLOW_UAT"] == "1" && !Rails.env.production?
  end

  def usable?
    connected? && server_ip.present? && self.class.india_region? && (live? || self.class.uat_allowed?) # X8
  end

  def record_test!(ok:, message: nil)
    update_columns(status: ok ? "connected" : "failed", last_tested_at: Time.current, last_test_message: message&.truncate(255), updated_at: Time.current)
  end

  # X7: true for the first caller of the day (India time) only, so a fund's refusals send support one email a day
  def claim_setup_alert!(today: Time.current.in_time_zone("Asia/Kolkata").to_date)
    mine = self.class.where(id:)
    mine.where(setup_alerted_on: nil).or(mine.where(setup_alerted_on: ...today)).update_all(setup_alerted_on: today) == 1
  end

  def serializable_hash(options = nil)
    super.except(*SECRET_ATTRIBUTES)
  end

  def to_s
    "#{entity&.name} · #{environment.upcase}"
  end

  private

  def india_region_only
    errors.add(:base, "KRA connections are only available in the India region") unless self.class.india_region?
  end

  # E8
  def aes_key_usable
    return if aes_key.blank? || Kra::Cvl::Cipher.key_bytes(aes_key)

    errors.add(:aes_key, "isn't a usable key. Paste the AES key exactly as CVL sent it.")
  end

  def reset_when_login_changes
    return if new_record?
    return unless TESTED_ATTRIBUTES.any? { |name| will_save_change_to_attribute?(name) }

    assign_attributes(status: "untested", token: nil, token_expires_at: nil, last_test_message: nil)
  end

  def record_security_event
    change = if destroyed? then "deleted"
             elsif previous_changes.key?("id") then "created"
             elsif LOGIN_ATTRIBUTES.any? { |name| previous_changes.key?(name) } then "credentials"
             elsif previous_changes.key?("server_ip") then "server"
             end
    return unless change

    SecurityEvents.record("kra_connection.changed", entity_id:, details: { change:, environment:, entity: entity&.name })
  end
end
