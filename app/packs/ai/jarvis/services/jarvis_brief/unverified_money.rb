# frozen_string_literal: true

# Money received from investors that nobody has verified yet: medium, with the amount and who it is from. Until it is verified it is not in
# the call's collected total and no payment confirmation goes out. Always live. The same figure as the lookups' `unverified_collected`.
module JarvisBrief
  class UnverifiedMoney
    NAMED = 3

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      waiting = @ctx.scoped(CapitalRemittance).where("(#{CapitalRemittance::UNVERIFIED_COLLECTED_CENTS_SQL}) > 0").unscope(:order)
      # One row for each fund and investor, added in SQL (capital_remittances is large)
      sums = waiting.group(:fund_id, :investor_id).sum(Arel.sql(CapitalRemittance::UNVERIFIED_COLLECTED_CENTS_SQL))
      return if sums.empty?

      currencies = Fund.where(id: sums.keys.map(&:first).uniq).pluck(:id, :currency).to_h
      totals = sums.each_with_object(Hash.new(0)) { |((fund_id, _), cents), out| out[currencies[fund_id]] += cents }
      amount = @ctx.money_by_currency(totals)
      investors = sums.keys.map(&:last).uniq.size
      @ctx.flag("medium", "Needs you", "#{amount} received from #{investors} #{'investor'.pluralize(investors)} is not verified yet: #{names(sums, currencies)}.",
                short: "#{amount} received is not verified", actions: [["Open #{first_label(waiting)}", first_path(waiting)]], key: "money_unverified")
      @ctx.ask("Which payments are waiting to be verified?")
    end

    private

    # "Iyer Family Office ₹80.00 L", the biggest first
    def names(sums, currencies)
      top = sums.sort_by { |_, cents| -cents }.first(NAMED)
      known = Investor.where(id: top.map { |(_, investor_id), _| investor_id }).pluck(:id, :investor_name).to_h
      listed = top.map { |(fund_id, investor_id), cents| "#{known[investor_id]} #{@ctx.money(cents, currencies[fund_id])}" }
      listed << "#{sums.size - NAMED} more" if sums.size > NAMED
      listed.to_sentence
    end

    # One waiting row opens that row; several open the list
    def only(waiting) = @only ||= waiting.limit(2).pluck(:id)
    def first_label(waiting) = only(waiting).one? ? "remittance" : "remittances"
    def first_path(waiting) = only(waiting).one? ? @ctx.paths.capital_remittance_path(only(waiting).first) : @ctx.paths.capital_remittances_path
  end
end
