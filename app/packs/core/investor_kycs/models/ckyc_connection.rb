# A fund's link to its CapHive-hosted Digio CKYC 2.0 service (design ①). Holds only the service
# address and the API login to it; CERSAI's consumer key/secret and the fund's private keys stay on
# the CKYC host (D2). Managed by CapHive admins in Admin › CKYC connections.
#
# openspec/changes/ckyc-2-0-digio/specs/kyc/ckyc-connection/spec.md
class CkycConnection < ApplicationRecord
  ENVIRONMENTS = %w[uat live].freeze
  STATUSES = %w[not_tested connected failed].freeze
  ENVIRONMENT_LABELS = { "uat" => "UAT (testing)", "live" => "Live" }.freeze
  STATUS_LABELS = { "not_tested" => "Not tested", "connected" => "Connected", "failed" => "Failed" }.freeze
  CERTIFICATES = %w[encryption signing mtls].freeze

  # CKYC 1.0 only signs, on the fund's own host; CapHive keeps the signing certificate for its expiry alert.
  # Encryption and mTLS are CKYC 2.0's, so the admin pages offer them only when the stack runs 2.0.
  def self.used_certificates
    Ckyc.v2? ? CERTIFICATES : %w[signing]
  end
  EXPIRY_ALERT_DAYS = 30
  # Hosts a service address may point at outside production, besides CKYC_ALLOWED_HOSTS
  DEV_HOSTS = %w[localhost 127.0.0.1].freeze

  belongs_to :entity
  # Security item 11: who changed a fund's connection, and when (the secret and certificates are not copied)
  audited except: %i[api_client_secret encryption_cert_pem signing_cert_pem mtls_cert_pem expiry_alerts]
  encrypts :api_client_secret

  attr_readonly :entity_id

  validates :environment, inclusion: { in: ENVIRONMENTS }
  validates :status, inclusion: { in: STATUSES }
  validates :service_url, :api_client_id, presence: true
  validates :api_client_secret, presence: true, on: :create
  validates :entity_id, uniqueness: { message: "This entity already has a CKYC connection" }
  validate :india_region_only
  validate :entity_has_fi_code
  validate :service_url_allowed
  validate :certificates_readable

  before_save :reset_status_when_login_changes
  before_save :read_certificate_expiry
  after_commit :record_security_event, on: %i[create update]

  # A blank secret on edit means "keep the saved one" - the form never shows it back (spec: Secret is
  # never shown back)
  def api_client_secret=(value)
    super if value.present? || new_record?
  end

  def self.india_region?
    # Same test as config/initializers/sidekiq.rb, which schedules the CKYC jobs: unset means not India
    ENV.fetch("AWS_REGION", "").start_with?("ap-south")
  end

  ENVIRONMENTS.each { |env| define_method(:"#{env}?") { environment == env } }
  STATUSES.each { |st| define_method(:"#{st}?") { status == st } }

  # CKYC actions run only on a Live connection whose last test passed (D10). Staging talks to Digio's UAT
  # service, so there CKYC_ALLOW_UAT=1 lets a Connected UAT connection count too (never in production; E49, A53).
  def usable?
    (live? || self.class.uat_allowed?) && connected? && self.class.india_region?
  end

  def self.uat_allowed?
    ENV["CKYC_ALLOW_UAT"] == "1" && !Rails.env.production?
  end

  # allow_unusable: the connection test itself runs before the connection is usable
  def client(allow_unusable: false)
    raise Ckyc::NotUsable, Ckyc::NotUsable::MESSAGE unless allow_unusable || usable?

    Ckyc::Client.new(base_url: service_url, client_id: api_client_id, client_secret: api_client_secret, branch_code:)
  end

  def fi_code
    entity&.entity_setting&.fi_code
  end

  def certificate_pem(name)
    self[:"#{name}_cert_pem"] if CERTIFICATES.include?(name.to_s)
  end

  def certificate_expires_on(name)
    self[:"#{name}_cert_expires_on"] if CERTIFICATES.include?(name.to_s)
  end

  # Days until the certificate expires; nil when none is saved
  def days_to_expiry(name, today = Time.zone.today)
    date = certificate_expires_on(name)
    date && (date - today).to_i
  end

  def record_test!(ok:, message: nil)
    update_columns(status: ok ? "connected" : "failed", last_tested_at: Time.current, last_test_message: message, updated_at: Time.current)
  end

  def to_s
    "#{entity&.name} · #{environment.upcase}"
  end

  private

  def india_region_only
    errors.add(:base, "CKYC is only available in the India region") unless self.class.india_region?
  end

  def entity_has_fi_code
    errors.add(:base, "Set the entity's FI code first") if entity && fi_code.blank?
  end

  def service_url_allowed
    return if service_url.blank?

    uri = URI.parse(service_url)
    host = uri.host.to_s.downcase
    ok = %w[http https].include?(uri.scheme) && host.present? && allowed_hosts.any? { |h| h.start_with?("*.") ? host.end_with?(h.delete_prefix("*")) : host == h }
    errors.add(:service_url, "is not an allowed CKYC host") unless ok
  rescue URI::InvalidURIError
    errors.add(:service_url, "is not an allowed CKYC host")
  end

  def allowed_hosts
    hosts = ENV.fetch("CKYC_ALLOWED_HOSTS", "").split(",").map { |h| h.strip.downcase }.compact_blank
    hosts += DEV_HOSTS + ["*.test"] unless Rails.env.production?
    hosts
  end

  def certificates_readable
    CERTIFICATES.each do |name|
      pem = certificate_pem(name)
      next if pem.blank? || !will_save_change_to_attribute?(:"#{name}_cert_pem")

      OpenSSL::X509::Certificate.new(pem)
    rescue OpenSSL::X509::CertificateError
      errors.add(:"#{name}_cert_pem", "is not a valid certificate (PEM)")
    end
  end

  def reset_status_when_login_changes
    return if new_record?
    # A test passed against UAT says nothing about Live: switching environment needs a new test (E50)
    return unless will_save_change_to_service_url? || will_save_change_to_api_client_id? || will_save_change_to_api_client_secret? ||
                  will_save_change_to_environment?

    self.status = "not_tested"
    self.last_test_message = nil
  end

  def read_certificate_expiry
    CERTIFICATES.each do |name|
      next unless will_save_change_to_attribute?(:"#{name}_cert_pem")

      pem = certificate_pem(name)
      self[:"#{name}_cert_expires_on"] = pem.present? ? OpenSSL::X509::Certificate.new(pem).not_after.in_time_zone.to_date : nil
    end
  end

  def record_security_event
    change = if previous_changes.key?("id") then "created"
             elsif previous_changes.key?("api_client_secret") then "secret_replaced"
             elsif previous_changes.key?("service_url") || previous_changes.key?("environment") then "service_changed"
             end
    return unless change

    SecurityEvents.record("ckyc_connection.changed", entity_id:, details: { change:, environment:, entity: entity&.name })
  end
end
