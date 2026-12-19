# frozen_string_literal: true

# Payments entered inside the window (the week, or since the last brief): the money-in tile, the "Money moved" table, a "money in" good
# flag, and the calls those payments finished ("Going well"). Totals are summed in SQL over the whole window; the rows are the newest 200
# (capital_remittance_payments is large).
module JarvisBrief
  class MoneyMoved
    COLUMNS = ["When", "Who", "What", "Fund", { label: "Amount", num: true }, "Comment"].freeze
    ROWS = 20

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      return if @ctx.payments.empty?

      totals = @ctx.scoped(CapitalRemittancePayment).where(created_at: @ctx.window_start..).group(:fund_id).sum(:amount_cents)
      currencies = Fund.where(id: totals.keys).pluck(:id, :currency).to_h
      by_currency = totals.each_with_object(Hash.new(0)) { |(fund_id, cents), sums| sums[currencies[fund_id]] += cents }
      @money_in = @ctx.money_by_currency(by_currency)
      count = @ctx.scoped(CapitalRemittancePayment).where(created_at: @ctx.window_start..).count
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
      fresh = @ctx.payments.any? { |payment| @ctx.new_since_marker?(payment.created_at) }
      @ctx.flag("low", "Going well", "#{@money_in} came in #{self.class.words(@ctx)} across #{count} #{'payment'.pluralize(count)}.", short: "#{@money_in} came in",
                                                                                                                                      kind: "good", who: "investor", key: "money_in", new: fresh)
    end

    def table(count)
      rows = @ctx.payments.first(ROWS).map do |payment|
        remittance = payment.capital_remittance
        fresh = @ctx.new_since_marker?(payment.created_at)
        [-payment.created_at.to_i, { cells: [@ctx.date(payment.created_at), remittance&.investor&.investor_name.to_s, "Payment on #{remittance&.capital_call&.name}",
                                             payment.fund&.name.to_s, @ctx.money(payment.amount_cents, payment.fund&.currency), fresh ? "New" : ""],
                                     link: (@ctx.paths.capital_remittance_path(remittance) if remittance) }]
      end
      @ctx.table(:money, "Money moved #{self.class.words(@ctx)}", COLUMNS, rows.sort_by(&:first).map(&:last))
      @ctx.tables[:money][:total] = count if @ctx.tables[:money]
    end
  end
end
