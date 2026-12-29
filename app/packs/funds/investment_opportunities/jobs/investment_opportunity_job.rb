class InvestmentOpportunityJob < ApplicationJob
  queue_as :default

  def perform(investment_opportunity_id)
    Chewy.strategy(:sidekiq) do
      @investment_opportunity = InvestmentOpportunity.find(investment_opportunity_id)
      # A job queued before the SPV was made must not reset its allocations (X17)
      next if @investment_opportunity.spv_converted?

      @investment_opportunity.expression_of_interests.update_all(allocation_amount_cents: 0, allocation_percentage: 0)

      pct = [@investment_opportunity.percentage_raised, 100].max
      @investment_opportunity.expression_of_interests.approved.each do |eoi|
        eoi.allocation_amount_cents = (eoi.amount_cents * 100.0 / pct).floor
        eoi.save
      end
    end
  end
end
