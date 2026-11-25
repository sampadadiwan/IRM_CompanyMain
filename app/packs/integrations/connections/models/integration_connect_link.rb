# A link a fund admin sends so a portfolio company's founder can connect the company's system (Xero)
# without a CapHive account (xero-connector card ①, D2). Only the SHA-256 of the token is stored; a
# link lasts 7 days, works once (a conditional update), and a newer link for the same company and
# email replaces it. It reveals the fund's and the company's names, nothing else.
# Worked examples H1, H2, E1–E3, X3.
class IntegrationConnectLink < ApplicationRecord
  VALID_FOR = 7.days

  belongs_to :entity
  belongs_to :investor
  belongs_to :sent_by, class_name: "User", optional: true
  belongs_to :integration_connection, optional: true

  attr_readonly :entity_id, :investor_id, :provider, :token_digest

  validates :provider, presence: true, length: { maximum: 30 }
  validates :email, presence: true, length: { maximum: 255 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validate :investor_in_entity

  def self.digest(token) = Digest::SHA256.hexdigest(token.to_s)

  # @return [[link, token]] — the token exists only in the email
  def self.issue!(entity:, investor:, provider:, email:, user:)
    token = SecureRandom.urlsafe_base64(32)
    link = transaction do
      where(investor_id: investor.id, provider:, email: email.to_s.strip.downcase, used_at: nil, replaced_at: nil)
        .update_all(replaced_at: Time.current, updated_at: Time.current)
      create!(entity:, investor:, provider:, email: email.to_s.strip.downcase, token_digest: digest(token),
              expires_at: VALID_FOR.from_now, sent_by: user)
    end
    [link, token]
  end

  # E1, E2, X3 — nil for an unknown, expired, used or replaced link
  def self.find_valid(token)
    return nil if token.blank? || token.to_s.length > 100

    link = find_by(token_digest: digest(token))
    link&.usable? ? link : nil
  end

  def usable? = used_at.nil? && replaced_at.nil? && expires_at.future?

  # Single use, under races
  def consume!(connection)
    self.class.where(id:, used_at: nil).update_all(used_at: Time.current, integration_connection_id: connection.id, updated_at: Time.current) == 1
  end

  def connector = IntegrationProviders.fetch(provider)

  # integration-portfolio-scale § 2 — the first time the founder opened it
  def mark_opened!
    self.class.where(id:, opened_at: nil).update_all(opened_at: Time.current) if opened_at.nil?
  end

  # Sent / Opened / Connected / Expired / Replaced, as the portfolio page shows it
  def state
    return "connected" if used_at
    return "replaced" if replaced_at
    return "expired" unless expires_at.future?

    opened_at ? "opened" : "sent"
  end

  private

  def investor_in_entity
    errors.add(:investor, "must be a portfolio company of this firm") unless investor && investor.entity_id == entity_id &&
                                                                             investor.category == "Portfolio Company"
  end
end
