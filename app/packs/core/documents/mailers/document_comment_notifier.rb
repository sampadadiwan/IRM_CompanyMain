# frozen_string_literal: true

# In-app alert when a fund-side colleague comments on a document: "Arjun Mehta commented on
# LPA – Ledger Showcase Fund (page 4)". Internal only - no email, no WhatsApp, not customisable;
# the bell is the channel (pdf-viewer-enhancements, design card ④). Recipients are chosen by
# DocumentCommentNotificationJob. Worked examples H19, H20 - openspec/changes/pdf-viewer-enhancements/business-rules.md
class DocumentCommentNotifier < BaseNotifier
  required_param :entity_id

  # BaseNotifier requires a mailer name; delivery by email is switched off below
  def mailer_name(_notification = nil)
    nil
  end

  # Picked as staff of the owning firm (fund_side?), as a task's assignee is
  def staff_notice?
    true
  end

  notification_methods do
    # In-app only: the email and WhatsApp deliveries BaseNotifier declares never fire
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
      comment = record
      "#{comment.user.full_name} commented on #{comment.document.name} (page #{comment.page_number})"
    end

    # Opens the document the comment is on
    def url
      Rails.application.routes.url_helpers.document_path(record.document_id)
    end
  end
end
