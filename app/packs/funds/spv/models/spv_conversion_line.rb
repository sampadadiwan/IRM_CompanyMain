# One expression of interest and the commitment it became (design ⑤). Undo trusts these rows, not guesses.
class SpvConversionLine < ApplicationRecord
  belongs_to :entity
  belongs_to :spv_conversion
  belongs_to :expression_of_interest
  belongs_to :investor
  belongs_to :investor_kyc, optional: true
  belongs_to :capital_commitment
  attr_readonly :entity_id, :spv_conversion_id
end
