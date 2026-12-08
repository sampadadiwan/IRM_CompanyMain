# frozen_string_literal: true

# Bell alert to a template's uploader when someone else fixed it through the Support Assistant
# (openspec/changes/add-sablon-template-check, design › Notifications; worked examples H15, E61).
# The uploader learns the live file changed and where the old one is kept. In-app only: no email, no
# WhatsApp. Sent once per fix (the fix's nonce is single use).
class TemplateFixedNotifier < BaseNotifier
  required_param :entity_id
  required_param :fixer_name
  required_param :copy_id

  # BaseNotifier requires a mailer name; delivery by email is switched off below
  def mailer_name(_notification = nil)
    nil
  end

  notification_methods do
    # In-app only: the email, WhatsApp and push deliveries BaseNotifier declares never fire
    def custom_notification_body_present?
      false
    end

    def email_enabled
      false
    end

    def whatsapp_enabled
      false
    end

    # H15 — "Meera Iyer fixed 'FATCA check' through the Support Assistant"
    def message
      "#{params[:fixer_name]} fixed '#{record.name}' through the Support Assistant. The old file is kept as a copy."
    end

    # The before-fix copy, so the uploader can compare
    def url
      Rails.application.routes.url_helpers.document_path(params[:copy_id], sub_domain: record.entity.sub_domain)
    end
  end
end
