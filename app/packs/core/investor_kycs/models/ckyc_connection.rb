# A fund's set-up for the CKYC registry, managed by CapHive admins in Admin › CKYC connections.
#
# CKYC 1.0 lookups call CERSAI directly (Ckyc::Cersai) with the fund's signing key and certificate, held here
# with the key encrypted. The service address and API login belong to a fund's hosted Digio service: only
# CKYC 2.0 (Ckyc.v2?) still uses them.
#
# openspec/changes/archive/2026-12-24-ckyc-direct-cersai-1-3/specs/kyc/ckyc-connection/spec.md
class CkycConnection < ApplicationRecord
  include WithServerIp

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

  # CERSAI's REQUEST_ID has at most 8 digits
  MAX_REQUEST_NUMBER = 99_999_999
  SECRET_ATTRIBUTES = %w[api_client_secret signing_private_key].freeze

  belongs_to :entity
  # Security item 11: who changed a fund's connection, and when (the secrets and certificates are not copied,
  # and the request counter moves on every lookup)
  audited except: %i[api_client_secret signing_private_key encryption_cert_pem signing_cert_pem mtls_cert_pem
                     expiry_alerts request_number setup_alerted_on]
  encrypts :api_client_secret
  encrypts :signing_private_key

  attr_readonly :entity_id

  validates :environment, inclusion: { in: ENVIRONMENTS }
  validates :status, inclusion: { in: STATUSES }
  validates :service_url, :api_client_id, presence: true, if: -> { Ckyc.v2? }
  validates :api_client_secret, presence: true, on: :create, if: -> { Ckyc.v2? }
  validate :signing_pair_usable, unless: -> { Ckyc.v2? }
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

  # The same for the signing key (H5); a PEM pasted from Windows is stored with Unix line endings (E4)
  def signing_private_key=(value)
    super(value.presence&.gsub(/\r\n?/, "\n")) if value.present? || new_record?
  end

  # The edit form sends the certificate back from a textarea, with CRLF line endings: the same certificate is not
  # a new one, or every save would reset the connection to Not tested (E3)
  def signing_cert_pem=(value)
    pem = value&.gsub(/\r\n?/, "\n")
    return if pem.present? && pem == signing_cert_pem&.gsub(/\r\n?/, "\n")

    super(pem)
  end

  # The fund's RSA key, which signs requests to CERSAI and opens its answers
  def signing_key
    OpenSSL::PKey::RSA.new(signing_private_key.to_s, "")
  end

  # The next CERSAI REQUEST_ID for this fund, as 8 digits. CERSAI refuses a number the fund already used that
  # day, so the counter only goes up, under a row lock, and never resets (design D7: E5, E10, E14).
  def next_request_number!
    number = self.class.transaction do
      current = self.class.lock.where(id:).pick(:request_number)
      raise ActiveRecord::RecordNotFound, "CkycConnection #{id}" unless current

      following = current >= MAX_REQUEST_NUMBER ? 1 : current + 1
      self.class.where(id:).update_all(request_number: following)
      following
    end
    format("%08d", number)
  end

  # True for the first caller of the day (India time) only, so a fund's setup refusals send ops one email a
  # day (design D9: H13, E24)
  def claim_setup_alert!(today: Ckyc::Cersai::Registry.today)
    mine = self.class.where(id:)
    mine.where(setup_alerted_on: nil).or(mine.where(setup_alerted_on: ...today)).update_all(setup_alerted_on: today) == 1
  end

  def serializable_hash(options = nil)
    super.except(*SECRET_ATTRIBUTES)
  end

  def self.india_region?
    # Same test as config/initializers/sidekiq.rb, which schedules the CKYC jobs: unset means not India
    ENV.fetch("AWS_REGION", "").start_with?("ap-south")
  end

  ENVIRONMENTS.each { |env| define_method(:"#{env}?") { environment == env } }
  STATUSES.each { |st| define_method(:"#{st}?") { status == st } }

  # CKYC actions run only on a Live connection whose last test passed (D10). On staging, CKYC_ALLOW_UAT=1 lets
  # a Connected UAT connection count too (never in production; E49, A53). CKYC 1.0 also needs the signing key:
  # a connection saved before lookups went direct to CERSAI has none until ops add it (E9).
  def usable?
    (live? || self.class.uat_allowed?) && connected? && self.class.india_region? &&
      (Ckyc.v2? || (signing_private_key.present? && server_ip.present?)) # X7: no server, no call
  end

  # CKYC 2.0 calls the fund's hosted service by its URL
  def server_ip_required?
    !Ckyc.v2?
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

  # X1-X5: a key and a certificate, readable, belonging together, the certificate in date. The last three are
  # checked when either is new, so a certificate that expires later doesn't block other edits.
  def signing_pair_usable
    if signing_private_key.blank? || signing_cert_pem.blank?
      errors.add(:base, "A CKYC connection needs the fund's signing key and certificate")
      return
    end
    return unless new_record? || will_save_change_to_signing_private_key? || will_save_change_to_signing_cert_pem?

    key = readable_signing_key
    return errors.add(:base, "The signing key could not be read") unless key

    certificate = OpenSSL::X509::Certificate.new(signing_cert_pem)
    errors.add(:base, "The signing certificate has expired") if certificate.not_after < Time.current
    errors.add(:base, "The signing key does not match the signing certificate") unless certificate.check_private_key(key)
  rescue OpenSSL::X509::CertificateError
    nil # certificates_readable names it
  end

  def readable_signing_key
    key = signing_key
    key if key.private?
  rescue OpenSSL::PKey::PKeyError
    nil
  end

  def reset_status_when_login_changes
    return if new_record?
    # A test passed against UAT says nothing about Live, and one passed with another key or certificate says
    # nothing about this one (E2, H4)
    # E1: nor does one passed through another server
    return unless %w[service_url api_client_id api_client_secret environment signing_private_key signing_cert_pem server_ip]
                  .any? { |name| will_save_change_to_attribute?(name) }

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
             elsif previous_changes.key?("signing_private_key") || previous_changes.key?("signing_cert_pem") then "signing_key"
             elsif previous_changes.key?("service_url") || previous_changes.key?("environment") then "service_changed"
             elsif previous_changes.key?("server_ip") then "server"
             end
    return unless change

    SecurityEvents.record("ckyc_connection.changed", entity_id:, details: { change:, environment:, entity: entity&.name })
  end
end
