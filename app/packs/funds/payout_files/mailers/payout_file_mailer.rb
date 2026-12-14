# frozen_string_literal: true

# ⑦ The internal payout file email. Dates are bare l(...) → "Dec 10, 2026" (EmailDateLocalization).
# Worked examples E22, H24 — openspec/changes/distribution-payout-files/business-rules.md
class PayoutFileMailer < ApplicationMailer
  helper ApplicationHelper
  helper CurrencyHelper

  # H24 — to the other approvers who may change the fund: a payout file was downloaded, by whom, for how much
  def batch_downloaded
    @payout_batch = PayoutBatch.find_by!(id: params[:payout_batch_id], entity_id: @entity.id)
    @capital_distribution = @payout_batch.capital_distribution
    send_mail(subject: "Payout file downloaded for #{@capital_distribution.title} — #{@payout_batch.payments_count} payments, " \
                       "#{@payout_batch.total.format}")
  end
end
