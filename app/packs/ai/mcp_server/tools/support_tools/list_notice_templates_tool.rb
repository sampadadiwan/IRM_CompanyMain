# frozen_string_literal: true

# MCP tool: the firm's email templates (add-support-assistant-coverage, card ④; H12, X11). Rows are the ones
# CustomNotificationPolicy#show? allows, worked out in SQL rather than per row: a company admin sees every
# template of the firm; anyone else only templates set on a fund they may open, or on that fund's calls and
# distributions — never the firm-level ones (X11), as on screen.
class ListNoticeTemplatesTool < ApplicationMcpTool
  extend McpListToolSupport
  extend McpFixedListSupport

  ontology "list_notice_templates"

  VISIBLE = lambda do |user|
    scope = Pundit.policy_scope(user, CustomNotification)
    next scope if user.has_cached_role?(:company_admin)

    # X11 — a non-admin: only templates on funds they may open (and those funds' calls and distributions)
    fund_ids = Pundit.policy_scope(user, Fund).unscope(:order).select(:id)
    scope.where(owner_type: "Fund", owner_id: fund_ids)
         .or(scope.where(owner_type: "CapitalCall", owner_id: CapitalCall.where(fund_id: fund_ids).select(:id)))
         .or(scope.where(owner_type: "CapitalDistribution", owner_id: CapitalDistribution.where(fund_id: fund_ids).select(:id)))
  end

  def self.call(server_context:, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil, group_by_field: nil)
    list_response(server_context:, model: CustomNotification, query:, sort:, limit: capped_limit(limit), aggregate:,
                  aggregate_field:, group_by_field:, base: VISIBLE, includes: [:owner]) do |template|
      # H12 — named fields only; never the body or the attachment-password setting
      { id: template.id, subject: template.subject, for_type: template.for_type, email_method: template.email_method,
        enabled: template.enabled, set_on: "#{template.owner_type} #{template.owner}",
        view_link: "/custom_notifications/#{template.id}" }
    end
  end
end
