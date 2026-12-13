# The Stakeholder Users list's cells, called by the column keys of InvestorAccess::LIST_COLUMNS / GRID_COLUMNS
# through RansackTableRow. Same markup the hand-built row had, so the default list looks unchanged.
class InvestorAccessDecorator < ApplicationDecorator
  # The stakeholder's name, linked to the investor
  def investor_link
    h.link_to object.investor_name, object.investor
  end

  # The user's name, linked to this access's show page when the viewer may open it; plain text otherwise
  def user_link
    # No user (should not happen: user is required), nothing to show
    return "" unless object.user

    # Same target and policy gate as the "View" action in the row's dropdown
    return object.user.name unless h.policy(object).show?

    h.link_to object.user.name, h.investor_access_path(object, investor_id: h.params[:investor_id])
  end

  # An advisor here acts for the investor; everyone else is the investor's own employee
  def access_type
    object.is_investor_advisor ? "Investor Advisor" : "Employee"
  end

  # The email, with the first cc address under it and a "+N more" badge listing the rest on hover
  def email_with_cc
    # No cc: just the email
    return object.email if object.cc.blank?

    cc_emails = object.cc.split(",").map(&:strip)
    parts = [object.email, h.tag.br, h.tag.span("cc: #{cc_emails.first}", class: "text-muted small")]
    # Remaining cc addresses go into a tooltip, one per line
    if cc_emails.size > 1
      parts << h.tag.span("+#{cc_emails.size - 1} more", class: "badge bg-secondary ms-1",
                                                         data: { bs_toggle: "tooltip", bs_placement: "top", bs_html: "true" },
                                                         title: h.safe_join(cc_emails[1..], h.tag.br), style: "cursor: default;")
    end
    h.safe_join(parts)
  end

  # Email on/off, with the topics this user is subscribed to
  def email_enabled_with_topics
    h.safe_join([display_boolean(object.email_enabled), h.tag.br, notification_topics])
  end

  # The topics this user is subscribed to, one badge each (a blank list means every topic)
  def notification_topics
    tags = object.tag_list.to_s.split(",").map(&:strip).compact_blank
    return h.tag.span("all topics", class: "badge bg-secondary-subtle text-secondary") if tags.none?

    h.safe_join(tags.map { |tag| h.tag.span(tag, class: "badge bg-primary-subtle text-primary me-1") })
  end

  # The user's phone with its calling code, e.g. "(91)9876543210"
  def phone_with_code
    "(#{object.user&.call_code})#{object.user&.phone}"
  end

  # WhatsApp switched on by the user themselves (the access's own switch is the whatsapp_enabled column)
  def user_whatsapp_enabled
    object.user&.whatsapp_enabled
  end

  # Who granted this access
  def granter_name
    object.granter&.name
  end
end
