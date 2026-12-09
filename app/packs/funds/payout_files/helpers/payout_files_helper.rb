# frozen_string_literal: true

# ① ② ⑦ Labels, badges and tooltips for the payout file screens, so every screen words a state the same way.
# openspec/changes/distribution-payout-files/design.md (card ①②, "Screen standards")
module PayoutFilesHelper
  ACCOUNT_CHOICE_LABELS = { "checking" => "Checking", "savings" => "Savings", "none" => "Not ACH" }.freeze

  # H1, H2 — grey No format · green Active (theme colours only). A saved format is active at once (no second
  # approver since 2026-12-09), including one saved while that rule still applied.
  def payout_format_status_badge(format)
    if format.new_record?
      tag.span(class: "badge bg-secondary-subtle text-secondary") { safe_join([tag.i(class: "ti ti-file-off me-1"), "No format"]) }
    else
      tag.span(class: "badge bg-success-subtle text-success") { safe_join([tag.i(class: "ti ti-circle-check me-1"), "Active"]) }
    end
  end

  # H2 — who last changed it, under the card title. Names are escaped here: FormCard's note is sanitized markup, not
  # escaped text.
  def payout_format_note(format)
    return "Not set up yet. Choose a format below and save; payout files can be downloaded once it is saved." if format.new_record?
    return "" unless format.changed_by

    "Changed by #{h(format.changed_by.full_name)} on #{l(format.changed_at.to_date)}"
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
  # ── payout batches (⑥ ⑦) ──────────────────────────────────────────────────

  # H23, E67, E68 — Open · n of m completed / Closed / Cancelled (closed is derived: every payment completed)
  def payout_batch_status_badge(batch)
    if batch.cancelled?
      tag.span(class: "badge bg-secondary-subtle text-secondary", id: "payout_batch_status_#{batch.id}") { safe_join([tag.i(class: "ti ti-ban me-1"), "Cancelled"]) }
    elsif batch.closed?
      tag.span(class: "badge bg-success-subtle text-success", id: "payout_batch_status_#{batch.id}",
               title: "Every payment in this file is completed", data: { bs_toggle: "tooltip" }) { safe_join([tag.i(class: "ti ti-check me-1"), "Closed · all completed"]) }
    else
      tag.span(class: "badge bg-info-subtle text-info", id: "payout_batch_status_#{batch.id}",
               title: "Holds its payments until they are completed or the file is cancelled", data: { bs_toggle: "tooltip" }) do
        safe_join([tag.i(class: "ti ti-clock me-1"), "Open · #{batch.completed_count} of #{batch.payments_count} completed"])
      end
    end
  end

  # H23 — under a cancelled batch: the reason, who and when
  def payout_batch_cancel_note(batch)
    return unless batch.cancelled?

    tag.div("#{batch.cancel_reason} — #{batch.cancelled_by&.full_name}, #{l(batch.cancelled_at.to_date)}", class: "small text-muted mt-1")
  end

  # Only the last 4 digits of an account are ever shown on a screen; the full number is only in the file
  def payout_masked_account(digits)
    digits.present? ? "••#{digits.to_s.last(4)}" : "—"
  end

  # H11 — "What to do" for a left-out payment: where to fix it, in plain words
  def payout_left_out_todo(row, fund)
    reason = row.reason
    kyc_link = row.kyc_id ? link_to("Open KYC", investor_kyc_path(row.kyc_id), target: "_blank", rel: "noopener") : nil
    case reason
    when /\AAlready completed/ then "Nothing to do — it is paid."
    when /\AAlready in open Batch/ then "Wait for the bank, then mark it completed — or cancel that batch on the Payout Files tab."
    when "Nothing to pay" then "Nothing to do — the net payable is zero or less."
    when "No KYC on this folio" then "Add a KYC to this investor's commitment."
    when /\ABank change awaiting/ then safe_join([kyc_link, ". Another KYC approver verifies the bank change."])
    # E102 — the KYC (and so its bank details) has not been checked by anyone at the firm
    when PayoutEligibility::KYC_NOT_VERIFIED then safe_join([kyc_link, ". Check its bank details and click Verify."])
    when /\AAccount number/ then safe_join([kyc_link, ". Enter the bank account number (4–17 letters or digits)."])
    when /\ARouting number/ then safe_join([kyc_link, ". Enter the 9-digit ABA number."])
    when /\AAccount type missing/ then safe_join([kyc_link, ". Pick the account type."])
    when /\AAccount type/
      safe_join(["Pay by wire, or map the type on ", link_to("Payout File Format", edit_fund_payout_file_format_path(fund), target: "_blank", rel: "noopener")])
    when /too large/ then "Pay by wire — one ACH entry can carry at most $99,999,999.99."
    else ""
    end
  end

  # E98 — a batch can hold thousands: the first few names, then how many more
  def payout_names_text(names, shown: 5)
    return names.to_sentence if names.size <= shown

    "#{names.first(shown).join(', ')} and #{names.size - shown} more"
  end

  # E74 — the Payout Files tab shows once the fund has a format or the distribution has a batch, to whoever may see it
  def payout_files_tab?(distribution)
    return false unless policy(PayoutBatch.new(capital_distribution: distribution, entity_id: distribution.entity_id)).index?

    PayoutFileFormat.exists?(fund_id: distribution.fund_id) || PayoutBatch.exists?(capital_distribution_id: distribution.id)
  end
end
