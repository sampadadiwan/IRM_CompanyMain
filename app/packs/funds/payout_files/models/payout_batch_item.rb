# frozen_string_literal: true

# ⑥ A payment as it was written into a payout file. No FK to the payment (D9): a deleted payment leaves its id behind
# and the item still shows what was paid. Only the account's last 4 digits are kept; the full number is in the file.
class PayoutBatchItem < ApplicationRecord
  belongs_to :payout_batch
  belongs_to :capital_distribution_payment, optional: true
  belongs_to :investor_kyc, optional: true

  monetize :amount_cents, with_currency: ->(item) { item.payout_batch.currency }
end
