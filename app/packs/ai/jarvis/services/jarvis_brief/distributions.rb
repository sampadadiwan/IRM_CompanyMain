# frozen_string_literal: true

# Distributions dated in the past whose investor payments are not all completed: medium, with the amount still to pay. One left open for
# longer than RECENT_DAYS is a line under Data issues with its amount (it used to be dropped: money owed to an investor since March was in no
# brief). The unpaid payments are counted and added in SQL (capital_distribution_payments is large), never loaded.
module JarvisBrief
  class Distributions
    RECENT_DAYS = 90
    LIMIT = 20

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      past = @ctx.scoped(CapitalDistribution).where(distribution_date: ...@ctx.today).pluck(:id)
      return if past.empty?

      open = @ctx.scoped(CapitalDistributionPayment).where(capital_distribution_id: past, completed: false).unscope(:order).group(:capital_distribution_id)
      @counts = open.count
      return if @counts.empty?

      @unpaid = open.sum(:net_payable_cents)
      dists = @ctx.scoped(CapitalDistribution).where(id: @counts.keys).order(distribution_date: :desc).includes(:fund).to_a
      recent, old = dists.partition { |dist| dist.distribution_date >= @ctx.today - RECENT_DAYS }
      recent.first(LIMIT).each { |dist| flag(dist) }
      stale(old) if old.any?
    end

    private

    def name_of(dist) = dist.title.presence || "Distribution #{dist.id}"

    def open_action(dist) = [["Open #{name_of(dist)}", @ctx.paths.capital_distribution_path(dist)]]

    def flag(dist)
      count = @counts[dist.id]
      amount = @unpaid[dist.id].to_d
      # A payment with no amount worked out yet is still not completed: only the money is left out
      money = " (#{@ctx.money(amount, dist.fund&.currency)})" if amount.positive?
      @ctx.flag("medium", "Needs you", "#{name_of(dist)} of #{dist.fund&.name} was dated #{@ctx.date(dist.distribution_date)} and #{count} #{'payment'.pluralize(count)}#{money} " \
                                       "#{count == 1 ? 'is' : 'are'} not completed.", short: "#{name_of(dist)} has unpaid investors",
                                                                                      actions: open_action(dist), key: "distribution_open:#{dist.id}")
    end

    def stale(dists)
      payments = dists.sum { |dist| @counts[dist.id] }
      totals = dists.group_by { |dist| dist.fund&.currency }.transform_values { |list| list.sum { |dist| @unpaid[dist.id].to_d } }
      amount = @ctx.money_by_currency(totals)
      biggest = dists.max_by { |dist| @unpaid[dist.id].to_d }
      where = dists.one? ? "#{name_of(biggest)} of #{biggest.fund&.name}" : "#{dists.size} distributions, the biggest #{name_of(biggest)} of #{biggest.fund&.name}"
      @ctx.flag("low", "Data issues", "#{payments} older distribution #{'payment'.pluralize(payments)}#{" of #{amount}" if amount.present?} " \
                                      "#{payments == 1 ? 'is' : 'are'} not marked completed: #{where}. If the money has gone out, mark #{payments == 1 ? 'it' : 'them'} completed.",
                short: "#{payments} older distribution #{'payment'.pluralize(payments)} not marked completed", kind: "data", actions: open_action(biggest), key: "distributions_stale")
    end
  end
end
