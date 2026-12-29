json.extract! expression_of_interest, :id, :entity_id, :user_id, :eoi_entity_id, :investment_opportunity_id, :amount_cents, :approved, :created_at, :updated_at
# Verified is the firm's own; the allocation is an investor's to see once it is settled
json.verified expression_of_interest.verified if eoi_firm_view?(expression_of_interest)
json.extract! expression_of_interest, :allocation_percentage, :allocation_amount_cents if eoi_allocation_shown?(expression_of_interest)
json.url expression_of_interest_url(expression_of_interest, format: :json)
