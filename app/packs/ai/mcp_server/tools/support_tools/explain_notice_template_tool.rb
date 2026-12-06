# frozen_string_literal: true

# MCP tool: which email template applies to one record and one kind of email (add-support-assistant-coverage,
# card ④; H11, E10, E11, X8, X10). It asks the record the same question the mailers ask —
# `record.custom_notification(email_method)`, which for a capital call or distribution falls back to the
# fund's — so it can never disagree with what was sent. Returns the first 500 characters of the text as
# plain text, and never the attachment-password setting.
class ExplainNoticeTemplateTool < ApplicationMcpTool
  extend McpFixedListSupport

  ontology "explain_notice_template"

  # The records that carry email templates (WithCustomNotifications)
  RECORD_TYPES = %w[CapitalCall CapitalDistribution Fund Deal Approval].freeze

  def self.call(server_context:, record_type:, record_id:, email_method:)
    # X10 — only records that carry templates
    return error("record_type must be one of: #{RECORD_TYPES.join(', ')}") unless RECORD_TYPES.include?(record_type.to_s)

    user = server_context[:user]
    # X8 — the record must be one the user may open
    record, message = McpRecordLookup.find(user, record_type, record_id)
    return error(message) unless record

    template = record.custom_notification(email_method.to_s)
    # E11 — nothing enabled applies
    return json(template_id: nil, message: "No custom template applies; CapHive's default text is used.") unless template
    # X11 — a template the user may not open on screen reads as not found
    return error("#{record_type} #{record_id} #{McpRecordLookup::NOT_FOUND}") unless Pundit.policy(user, template).show?

    # H11, E10 — say whether it is the record's own or inherited from the fund
    from = template.owner == record ? record_type.underscore.humanize.downcase : template.owner_type.underscore.humanize.downcase
    json(template_id: template.id, subject: template.subject, enabled: template.enabled, email_method: template.email_method,
         from:, text: cut_text(template.body, 500), view_link: "/custom_notifications/#{template.id}")
  end
end
