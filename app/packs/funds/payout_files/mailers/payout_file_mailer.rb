# frozen_string_literal: true

# ⑦ The two internal payout file emails. Dates are bare l(...) → "Dec 10, 2026" (EmailDateLocalization).
# Worked examples H8, E22, E23, H24 — openspec/changes/distribution-payout-files/business-rules.md
class PayoutFileMailer < ApplicationMailer
  helper ApplicationHelper
  helper CurrencyHelper

  # H8 — to each other approver who may change the fund: what changed, who changed it, and what to do
  def format_needs_confirmation
    @payout_file_format = PayoutFileFormat.find_by!(id: params[:payout_file_format_id], entity_id: @entity.id)
    @fund = @payout_file_format.fund
    send_mail(subject: "Payout file format for #{@fund.name} needs a second approver")
  end

  # H24 — to the other approvers who may change the fund: a payout file was downloaded, by whom, for how much
  def batch_downloaded
    @payout_batch = PayoutBatch.find_by!(id: params[:payout_batch_id], entity_id: @entity.id)
    @capital_distribution = @payout_batch.capital_distribution
    send_mail(subject: "Payout file downloaded for #{@capital_distribution.title} — #{@payout_batch.payments_count} payments, " \
                       "#{@payout_batch.total.format}")
  end
end
