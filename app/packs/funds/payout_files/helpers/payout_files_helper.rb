# frozen_string_literal: true

# ① ② ⑦ Labels, badges and tooltips for the payout file screens, so every screen words a state the same way.
# openspec/changes/distribution-payout-files/design.md (card ①②, "Screen standards")
module PayoutFilesHelper
  ACCOUNT_CHOICE_LABELS = { "checking" => "Checking", "savings" => "Savings", "none" => "Not ACH" }.freeze

  # H1, H2, H7, H9 — grey No format · blue Awaiting confirmation · green Active (theme colours only)
  def payout_format_status_badge(format)
    if format.new_record?
      tag.span(class: "badge bg-secondary-subtle text-secondary") { safe_join([tag.i(class: "ti ti-file-off me-1"), "No format"]) }
    elsif format.awaiting?
      tag.span(class: "badge bg-info-subtle text-info") { safe_join([tag.i(class: "ti ti-hourglass me-1"), "Awaiting confirmation"]) }
    else
      tag.span(class: "badge bg-success-subtle text-success") { safe_join([tag.i(class: "ti ti-circle-check me-1"), "Active"]) }
    end
  end

  # H2, H7, H9 — who changed it and who confirmed it, under the card title. Names are escaped here: FormCard's note
  # is sanitized markup, not escaped text.
  def payout_format_note(format, notified: [])
    return "Not set up yet. Choose a format below and save; another approver then confirms it." if format.new_record?

    parts = []
    if format.changed_by
      parts << "Changed by #{h(format.changed_by.full_name)} on #{l(format.changed_at.to_date)}"
      # Who was told about it (awaiting only — once confirmed, the alert is history)
      parts << "#{h(notified.map(&:full_name).to_sentence)} #{notified.one? ? 'was' : 'were'} notified" if format.awaiting? && notified.any?
    end
    parts << payout_format_confirmed_text(format) if format.active? && format.confirmed_by
    parts.join(" · ")
  end

  # H7 "confirmed by Anil Rao on Dec 10, 2026"; H9 "confirmed by Meera Shah (also made the change) on …"
  def payout_format_confirmed_text(format)
    who = h(format.confirmed_by.full_name)
    who += " (also made the change)" if format.only_approver
    "Confirmed by #{who} on #{l(format.confirmed_at.to_date)}"
  end

  # ② E18 — one line per changed setting: "Entry description: DISTRIB → DIVIDEND". The fund's own account number is
  # never shown, only that it changed (H4).
  # sources: the format's routing source options ({ "field:aba_routing_number" => "ABA Routing Number" }), so a
  # routing source reads as the field's label, not its key.
  def payout_format_change_line(change, sources: {})
    return "#{change[:label]} changed" if change[:label] == PayoutFileFormat::SETTING_LABELS["offset_account_number"]

    from = sources[change[:from]] || payout_format_value_text(change[:from])
    to = sources[change[:to]] || payout_format_value_text(change[:to])
    from.present? ? "#{change[:label]}: #{from} → #{to}" : "#{change[:label]}: #{to}"
  end

  # How a stored setting reads in the popup
  def payout_format_value_text(value)
    case value
    when nil, "" then ""
    when true then "On"
    when false then "Off"
    when Hash then value.map { |type, choice| "#{type.to_s.strip} → #{ACCOUNT_CHOICE_LABELS.fetch(choice.to_s, choice)}" }.join(", ")
    when "nacha" then "NACHA (US ACH)"
    when "bank_template" then "Bank template"
    when PayoutFileFormat::IFSC_SOURCE then "#{sys_t('investor_kyc.bank_routing_number')} (KYC)"
    else value.to_s.delete_prefix(PayoutFileFormat::FIELD_SOURCE_PREFIX)
    end
  end

  # One action-summary card, as in the KYC Request Updates popup. tone: :info, :warning, :success or :danger.
  PAYOUT_CARD_TONES = {
    info: ["#eff6ff", "#dbeafe", "#2563eb"], warning: ["#fffbeb", "#fef3c7", "#d97706"],
    success: ["#f0fdf4", "#dcfce7", "#16a34a"], danger: ["#fef2f2", "#fee2e2", "#dc2626"]
  }.freeze

  def payout_action_card(tone:, icon:, title:, body: nil, id: nil)
    background, circle, colour = PAYOUT_CARD_TONES.fetch(tone)
    tag.div(class: "d-flex align-items-start gap-3 p-3 rounded-3", style: "background:#{background};", id:) do
      icon_tag = tag.span(class: "rounded-circle d-flex align-items-center justify-content-center flex-shrink-0",
                          style: "width:36px;height:36px;background:#{circle};") do
        tag.i(class: "ti ti-#{icon} fs-5", style: "color:#{colour};")
      end
      text = tag.div do
        safe_join([tag.div(title, class: "fw-semibold text-dark lh-sm"),
                   (tag.div(body, class: "text-muted small mt-1") if body.present?)].compact)
      end
      safe_join([icon_tag, text])
    end
  end

  # A help icon with a tooltip, as on the rest of the app's forms
  def payout_help(text)
    tag.i(class: "ti ti-info-circle text-muted", title: text, data: { bs_toggle: "tooltip" })
  end
end
