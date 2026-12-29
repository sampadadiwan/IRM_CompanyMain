# frozen_string_literal: true

# Payments entered inside the window but dated more than JarvisBriefingKinds::BACKDATE_DAYS before entry: history being keyed in, which
# may be a duplicate. Read from the window's newest payments (no extra query).
module JarvisBrief
  class DataIssues
    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      late = @ctx.payments.select { |payment| payment.payment_date && payment.payment_date < payment.created_at.to_date - JarvisBriefingKinds::BACKDATE_DAYS }
      late.first(5).each do |payment|
        remittance = payment.capital_remittance
        who = remittance&.investor&.investor_name
        @ctx.flag("low", "Data issues", "A payment of #{@ctx.money(payment.amount_cents, payment.fund&.currency)} from #{who} was entered on " \
                                        "#{@ctx.date(payment.created_at)} but dated #{@ctx.date(payment.payment_date)}. Check it is not a duplicate.",
                  short: "a backdated payment from #{who}", kind: "data", who: "fund",
                  actions: (remittance ? [["Open payment", @ctx.paths.capital_remittance_path(remittance)]] : []),
                  key: "backdated:#{payment.id}", new: @ctx.new_since_marker?(payment.created_at))
      end
    end
  end
end
