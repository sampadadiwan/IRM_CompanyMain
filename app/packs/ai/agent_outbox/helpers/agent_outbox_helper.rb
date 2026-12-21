# frozen_string_literal: true

# Badges, money and sentences for the Outbox screens (add-jarvis-outbox, design card ④). Status colours as designed:
# sent = success, pending = info, held / expired / discarded / withdrawn = secondary, failed = danger.
module AgentOutboxHelper
  STATUS_BADGES = {
    "pending" => "bg-info-subtle text-info", "held" => "bg-secondary-subtle text-secondary", "approved" => "bg-info-subtle text-info",
    "sending" => "bg-info-subtle text-info", "sent" => "bg-success-subtle text-success", "failed" => "bg-danger-subtle text-danger",
    "discarded" => "bg-secondary-subtle text-secondary", "withdrawn" => "bg-secondary-subtle text-secondary",
    "expired" => "bg-secondary-subtle text-secondary"
  }.freeze

  STATUS_TIPS = {
    "pending" => "Waiting for someone to approve it. Nothing is sent until then.",
    "held" => "Put on hold by a person. It stays here until released, approved or discarded.",
    "approved" => "Approved. The email is queued.",
    "sending" => "The email is being sent now.",
    "sent" => "Sent to the investor's contacts.",
    "failed" => "It could not be sent. The reason is shown with it.",
    "discarded" => "A person decided not to send it.",
    "withdrawn" => "Withdrawn by CapHive because it no longer applies (for example the amount was paid).",
    "expired" => "Not approved within 72 hours, so it was dropped. Draft it again for current figures."
  }.freeze

  def outbox_status_badge(message)
    status = message.display_status
    content_tag(:span, status.capitalize, class: "badge #{STATUS_BADGES.fetch(status, 'bg-secondary-subtle text-secondary')}",
                                          data: { bs_toggle: "tooltip" }, title: STATUS_TIPS[status])
  end

  # "Withdrawn · Paid in full", "Discarded by Arjun Rao", "Failed · The email could not be queued."
  def outbox_status_text(message)
    status = message.display_status
    label = status.capitalize
    detail = status == "expired" ? nil : message.status_detail.presence
    return label if detail.blank?

    detail.start_with?(label) ? detail : "#{label} · #{detail.sub(/\A./, &:upcase)}"
  end

  # The outstanding figure as the app shows money (₹62,00,000.00), from the stored text - never recomputed
  def outbox_amount(message)
    figures = message.quoted_figures.to_h
    return "—" if figures["outstanding"].blank? || figures["currency"].blank?

    money = Money.from_amount(BigDecimal(figures["outstanding"]), figures["currency"])
    money_to_currency(money, {})
  end

  # H217 — how the approver proved it: " with passkey “MacBook Touch ID”" or " with a code"
  def outbox_confirmation_words(approval)
    return "" unless approval&.confirmation_method

    approval.confirmation_method == "passkey" ? " with passkey “#{approval.webauthn_credential&.nickname || 'removed passkey'}”" : " with a code"
  end

  def outbox_expiry(message)
    l(message.expires_at.to_date)
  end

  def outbox_kind_label(message)
    message.kind_definition.label
  end

  def outbox_tab_title(tab)
    { "pending" => "Pending", "held" => "Held", "sent" => "Sent", "other" => "Other" }.fetch(tab)
  end

  def outbox_record_link(message)
    record = message.record
    case record
    when CapitalRemittance then link_to(record.capital_call.to_s, capital_remittance_path(record), class: "text-decoration-none")
    when InvestorKyc then link_to(record.full_name.presence || "KYC", investor_kyc_path(record), class: "text-decoration-none")
    when KpiReport then link_to(message.kind_definition.record_label(record), kpi_report_path(record), class: "text-decoration-none")
    else "—"
    end
  end

  # One audit line in words: "Drafted by Jarvis for Meera Iyer", "Held by Meera Iyer", "Note edited by Arjun Rao" (H217)
  def agent_outbox_history_sentence(audit, message)
    who = audit.user&.full_name
    changes = audit.audited_changes
    return "Drafted by #{message.source == 'jarvis' ? 'Jarvis' : 'the Outbox'} for #{message.requested_by.full_name}" if audit.action == "create"
    return "Note edited by #{who || 'a user'}" if changes.key?("note") && !changes.key?("status")

    status = changes["status"]
    return nil unless status

    to = Array(status).last
    case to
    when "held" then "Held by #{who}"
    when "pending" then who ? "Released by #{who}" : "Back to pending: #{message.status_detail.presence || 'something changed'}"
    when "discarded" then "Discarded by #{who}"
    when "approved" then "Approved by #{message.approval&.user&.full_name || who}#{outbox_confirmation_words(message.approval)}"
    when "sent" then "Sent"
    when "failed" then "Failed: #{message.status_detail}"
    when "withdrawn" then "Withdrawn: #{message.status_detail}"
    when "expired" then "Expired"
    end
  end
end
