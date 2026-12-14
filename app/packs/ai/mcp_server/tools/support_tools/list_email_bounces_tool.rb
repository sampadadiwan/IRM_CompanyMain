# frozen_string_literal: true

# MCP tool: email bounces and complaints for the user's firm in a date window of at most 90 days
# (add-support-assistant, new tool 4; E31).
class ListEmailBouncesTool < ApplicationMcpTool
  ontology "list_email_bounces"

  MAX_WINDOW_DAYS = 90
  MAX_ROWS = 200

  def self.call(server_context:, from_date:, to_date:, recipient_email: nil)
    from = Date.iso8601(from_date.to_s)
    to = Date.iso8601(to_date.to_s)
    # E31 — the window rule, said so the model can retry
    return error("to_date must be on or after from_date") if to < from
    return error("The window can be at most #{MAX_WINDOW_DAYS} days; narrow from_date and to_date") if (to - from).to_i > MAX_WINDOW_DAYS

    # The firm's own bounces only (also for a CapHive support user calling over /mcp)
    bounces = Pundit.policy_scope(server_context[:user], EmailBounceEvent)
                    .where(entity_id: server_context[:entity]&.id, occurred_at: from.beginning_of_day..to.end_of_day)
    bounces = bounces.where(recipient_email: recipient_email.to_s.strip.downcase) if recipient_email.present?
    json(bounces.order(occurred_at: :desc).limit(MAX_ROWS).map do |bounce|
      { occurred_at: bounce.occurred_at, event_type: bounce.event_type, bounce_type: bounce.bounce_type,
        recipient_email: bounce.recipient_email, reason: bounce.diagnostic_code.to_s.truncate(200) }
    end)
  rescue Date::Error
    error("from_date and to_date must be dates as YYYY-MM-DD")
  end
end
