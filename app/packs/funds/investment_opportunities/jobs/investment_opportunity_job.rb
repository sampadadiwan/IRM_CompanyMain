# Shares the raise among the approved expressions of interest. Allocations set by hand are kept and the others are
# worked out around them. H11, E18, X21, X24 — openspec/changes/us-spv-vehicle-and-conversion/business-rules.md
class InvestmentOpportunityJob < ApplicationJob
  queue_as :default

  def perform(investment_opportunity_id)
    Chewy.strategy(:sidekiq) do
      @investment_opportunity = InvestmentOpportunity.find(investment_opportunity_id)
      # The row lock keeps out an allocation being set by hand at the same moment
      @investment_opportunity.with_lock { allocate }
    end
  end

  private

  def allocate
    # A job queued before the SPV was made, or before allocations were locked, must not reset them (X17, X21)
    return if @investment_opportunity.spv_converted? || @investment_opportunity.lock_allocations

    left = @investment_opportunity.fund_raise_amount_cents - @investment_opportunity.manual_allocation_cents
    # X24 — the raise was lowered since: the user was told before the job was queued
    return if left.negative?

    calculated = @investment_opportunity.expression_of_interests
    any_manual = calculated.manually_allocated.exists?
    calculated = calculated.where(allocation_manual: false) if any_manual
    calculated.update_all(allocation_amount_cents: 0, allocation_percentage: 0)

    eois = calculated.approved.to_a
    share = any_manual ? share_of(left, eois) : share_of_raise
    eois.each do |eoi|
      eoi.allocation_amount_cents = share.call(eoi.amount_cents)
      eoi.save
    end
  end

  # Both return: EOI amount => allocation, in cents
  # E18 — nothing set by hand: everyone in proportion to the raise
  def share_of_raise
    pct = [@investment_opportunity.percentage_raised, 100].max
    ->(amount) { (amount * 100.0 / pct).floor }
  end

  # H11 — what is left of the raise, in proportion; multiplied before dividing so the total never exceeds it
  def share_of(left, eois)
    asked = eois.sum(&:amount_cents)
    ->(amount) { asked <= left ? amount : (amount * left / asked).floor }
  end
end
