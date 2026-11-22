# The Approval Responses list's cells, called by the column keys of ApprovalResponse::LIST_COLUMNS through
# RansackTableRow (openspec/changes/grid-columns-inline-settings — D21). Same markup the hand-built row had.
class ApprovalResponseDecorator < ApplicationDecorator
  STATUS_COLORS = %w[bg-success bg-warning bg-secondary bg-info bg-primary bg-light bg-dark].freeze

  # Display-only: a Tabler icon that reads as the response option's meaning. Options are free text
  # (approvals.response_status), so anything unrecognised gets a neutral clipboard icon.
  def self.status_icon(status)
    case status.to_s.strip.downcase
    when "approved", "yes", "accepted", "agree", "agreed", "consent", "consented" then "ti-circle-check"
    when "rejected", "no", "declined", "disagree", "refused" then "ti-circle-x"
    when "pending" then "ti-hourglass"
    when "abstain", "abstained" then "ti-circle-minus"
    else "ti-clipboard-text"
    end
  end

  def investor_link
    h.link_to object.investor
  end

  def investor_tags
    object.investor.tag_list
  end

  def response_user_name
    object.response_user&.full_name
  end

  # The status as a badge, coloured by its place in the approval's response statuses
  def status_badge
    idx = object.approval.response_status&.split(",")&.index(object.status) || 0
    h.tag.span(object.status, class: "badge #{STATUS_COLORS[idx]}")
  end

  def updated_on
    h.l object.updated_at
  end
end
