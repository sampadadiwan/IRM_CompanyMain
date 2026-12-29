# frozen_string_literal: true

# KYCs that expired in the last 90 days. One that belongs to an investor still owing on a call is high (the money cannot be taken in
# cleanly); the rest are medium. Always live.
module JarvisBrief
  class Kycs
    RECENT_DAYS = 90
    LIMIT = 50
    NAMED = 4

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      kycs = @ctx.scoped(InvestorKyc).where(expiry_date: (@ctx.today - RECENT_DAYS)...@ctx.today).order(expiry_date: :desc).limit(LIMIT)
                 .pluck(:id, :full_name, :investor_id, :expiry_date)
      return if kycs.empty?

      owing = owing_investors(kycs.pluck(2))
      blocking, other = kycs.partition { |kyc| owing.include?(kyc[2]) }
      flag("high", blocking, "in a call that is not fully paid", "KYC expired for #{blocking.size} paying #{'investor'.pluralize(blocking.size)}", "kyc_blocking") if blocking.any?
      flag("medium", other, "expired in the last #{RECENT_DAYS} days", "#{other.size} other #{'KYC'.pluralize(other.size)} expired", "kyc_expired") if other.any?
      @ctx.tile(:kycs, "KYCs expired", kycs.size.to_s, sub: "last #{RECENT_DAYS} days", tone: blocking.any? ? "bad" : "warn")
      @ctx.ask("Which KYCs have expired?")
    end

    private

    # Investors who still owe on an approved call, due or not (ids only, distinct in SQL). Not by status: a row whose money has arrived and
    # waits to be verified reads Pending, and a draft call asks nobody for money yet.
    def owing_investors(investor_ids)
      @ctx.scoped(CapitalRemittance).where(investor_id: investor_ids.compact, capital_call_id: CapitalCall.where(approved: true).select(:id))
          .where("(#{CapitalRemittance::OUTSTANDING_CENTS_SQL}) > ?", CapitalRemittance::LATE_ALLOWANCE_CENTS)
          .unscope(:order).distinct.pluck(:investor_id)
    end

    def flag(severity, list, why, short, key)
      named = list.first(NAMED).map { |_, name, _, expiry| "#{name} (#{@ctx.date(expiry)})" }.to_sentence
      more = list.size > NAMED ? " and #{list.size - NAMED} more" : ""
      text = "#{list.size} #{'KYC'.pluralize(list.size)} #{why}: #{named}#{more}."
      @ctx.flag(severity, "Needs you", text, short:, who: "investor", actions: [["Open #{list.first[1]}", @ctx.paths.investor_kyc_path(list.first[0])]], key:)
    end
  end
end
