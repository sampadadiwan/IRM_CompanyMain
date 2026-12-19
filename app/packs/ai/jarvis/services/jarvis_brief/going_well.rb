# frozen_string_literal: true

# Calls that a payment inside the window brought to fully collected. The calls are found from the window's payments (ids only,
# distinct in SQL), then checked against the call's own totals.
module JarvisBrief
  class GoingWell
    LIMIT = 10
    # Named one by one; the rest are one line, so good news never pushes the problems off the card (owner's mock: two Going well lines)
    NAMED = 3

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      call_ids = @ctx.scoped(CapitalRemittancePayment).where(created_at: @ctx.window_start..).joins(:capital_remittance).distinct.limit(200)
                     .pluck("capital_remittances.capital_call_id")
      return if call_ids.empty?

      calls = @ctx.scoped(CapitalCall).where(id: call_ids).where("capital_calls.call_amount_cents > 0 AND capital_calls.collected_amount_cents >= capital_calls.call_amount_cents")
                  .order(due_date: :desc).limit(LIMIT).includes(:fund).to_a
      calls.first(NAMED).each { |call| named(call) }
      rest = calls.size - NAMED
      return unless rest.positive?

      @ctx.flag("low", "Going well", "#{rest}#{'+' if calls.size == LIMIT} more #{'call'.pluralize(rest)} fully collected #{MoneyMoved.words(@ctx)}.",
                short: "#{rest} more calls fully collected", kind: "good", who: "investor", key: "call_collected:more")
    end

    private

    def named(call)
      fresh = @ctx.payments.any? { |payment| payment.capital_remittance&.capital_call_id == call.id && @ctx.new_since_marker?(payment.created_at) }
      @ctx.flag("low", "Going well", "#{call.name} of #{call.fund&.name} is fully collected: #{@ctx.money(call.collected_amount_cents, call.fund&.currency)}.",
                short: "#{call.name} is fully collected", kind: "good", who: "investor", actions: [["Open #{call.name}", @ctx.paths.capital_call_path(call)]],
                key: "call_collected:#{call.id}", new: fresh)
    end
  end
end
