# frozen_string_literal: true

# In-app alert to CapHive super users when the Support Assistant's read log flags something: a path
# trick (X18), a secret removed from an answer (X30), a user's tenth denied read in a day (E27), or a
# code copy refused at build (X25). Internal only: no email, no WhatsApp — the bell is the channel.
#
# @see openspec/changes/add-support-assistant/design.md (Notifications)
class SupportAssistantReadFlaggedNotifier < BaseNotifier
  required_param :entity_id

  # BaseNotifier requires a mailer name; delivery by email is switched off below.
  def mailer_name(_notification = nil)
    nil
  end

  notification_methods do
    # In-app only: the email and WhatsApp deliveries BaseNotifier declares never fire.
    def custom_notification_body_present?
      false
    end

    def email_enabled
      false
    end

    def whatsapp_enabled
      false
    end

    def message
      read = record
      who = "#{read.user&.full_name} (#{read.entity&.name})"
      case read.reason
      when "secret_in_answer" then "Support Assistant: secret removed from an answer in #{who}'s chat"
      when "many_denials" then "Support Assistant: #{SupportAssistantRead::MANY_DENIALS} denied reads today in #{who}'s chat"
      when "build_scan_failed" then "Support Assistant code copy for #{read.code_rev.first(12)} not published: #{read.argument_summary}"
      else "Support Assistant: blocked read in #{who}'s chat"
      end
    end

    def url
      Rails.application.routes.url_helpers.admin_support_assistant_reads_path(flagged: true)
    end
  end
end
