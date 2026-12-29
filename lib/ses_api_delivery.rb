# frozen_string_literal: true

# Sends a finished email through Amazon's email API (SES v2) instead of SMTP. Used only in a recovery
# region (EmailService). Same message, same headers: only the way it reaches Amazon differs.
class SesApiDelivery
  # One per process: it keeps its connections open between emails
  def self.client(region)
    require "aws-sdk-sesv2"
    @client ||= Aws::SESV2::Client.new(region: region,
                                       access_key_id: Rails.application.credentials[:AWS_ACCESS_KEY_ID],
                                       secret_access_key: Rails.application.credentials[:AWS_SECRET_ACCESS_KEY])
  end

  # Action Mailer passes the settings given to add_delivery_method; :client is replaced in tests
  attr_accessor :settings

  def initialize(settings)
    @settings = settings
  end

  def deliver!(mail)
    request = {
      from_email_address: mail.smtp_envelope_from,
      # Everyone, Bcc included: as with SMTP, Bcc is not written in the message itself
      destination: { to_addresses: mail.smtp_envelope_to },
      content: { raw: { data: mail.encoded } }
    }
    # Which bounce tracking to use; set by ApplicationMailer on notification emails only
    configuration_set = mail["X-SES-CONFIGURATION-SET"]&.value
    request[:configuration_set_name] = configuration_set if configuration_set
    client.send_email(request)
  end

  private

  def client
    settings[:client] || self.class.client(settings.fetch(:region))
  end
end
