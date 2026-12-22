# frozen_string_literal: true

# Money that arrived inside the window (the week, or since the last brief): the money-in tile, the "Money moved" table and a "money in"
# good flag. Counted by the day it was PAID (Context#money_in): a firm keying in two years of history had not taken ₹205 crore this week.
# Totals are summed in SQL over the whole window; the rows are the newest 200 (capital_remittance_payments is large).
module JarvisBrief
  class MoneyMoved
    COLUMNS = ["When", "Who", "What", "Fund", { label: "Amount", num: true }, "Comment"].freeze
    ROWS = 20

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      return if @ctx.arrived.empty?

      totals = @ctx.money_in.group(:fund_id).sum(:amount_cents)
      currencies = Fund.where(id: totals.keys).pluck(:id, :currency).to_h
      by_currency = totals.each_with_object(Hash.new(0)) { |(fund_id, cents), sums| sums[currencies[fund_id]] += cents }
      @money_in = @ctx.money_by_currency(by_currency)
      count = @ctx.money_in.count
      table(count)
      tile(count)
      good(count)
    end

    def self.words(ctx) = ctx.week? ? "this week" : "since your last brief"

    private

    def tile(count)
      label = @ctx.week? ? "Money in this week" : "Money in since last brief"
      @ctx.tile(:money, label, @money_in, sub: "#{count} #{'payment'.pluralize(count)}", tone: "good")
    end

    def good(count)
      fresh = @ctx.arrived.any? { |payment| @ctx.new_since_marker?(payment.created_at) }
      @ctx.flag("low", "Going well", "#{@money_in} came in #{self.class.words(@ctx)} across #{count} #{'payment'.pluralize(count)}.", short: "#{@money_in} came in",
                                                                                                                                      kind: "good", who: "investor", key: "money_in", new: fresh)
    end

    def table(count)
      rows = @ctx.arrived.first(ROWS).map do |payment|
        remittance = payment.capital_remittance
        fresh = @ctx.new_since_marker?(payment.created_at)
        { cells: [@ctx.date(payment.payment_date), remittance&.investor&.investor_name.to_s, "Payment on #{remittance&.capital_call&.name}",
                  payment.fund&.name.to_s, @ctx.money(payment.amount_cents, payment.fund&.currency), fresh ? "New" : ""],
          link: (@ctx.paths.capital_remittance_path(remittance) if remittance) }
      end
      @ctx.table(:money, "Money moved #{self.class.words(@ctx)}", COLUMNS, rows)
      @ctx.tables[:money][:total] = count if @ctx.tables[:money]
    end
  end
end
