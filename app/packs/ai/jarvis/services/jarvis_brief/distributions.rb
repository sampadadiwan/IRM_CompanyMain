# frozen_string_literal: true

# Distributions dated in the past whose investor payments are not all completed: medium. The unpaid payments are counted in SQL
# (capital_distribution_payments is large), never loaded.
module JarvisBrief
  class Distributions
    RECENT_DAYS = 90
    LIMIT = 20

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      dists = @ctx.scoped(CapitalDistribution).where(distribution_date: (@ctx.today - RECENT_DAYS)...@ctx.today).order(:distribution_date).limit(LIMIT).includes(:fund).to_a
      return if dists.empty?

      open = @ctx.scoped(CapitalDistributionPayment).where(capital_distribution_id: dists.map(&:id), completed: false).group(:capital_distribution_id).count
      dists.each do |dist|
        count = open.fetch(dist.id, 0)
        next unless count.positive?

        name = dist.title.presence || "Distribution #{dist.id}"
        @ctx.flag("medium", "Needs you", "#{name} of #{dist.fund&.name} was dated #{@ctx.date(dist.distribution_date)} and #{count} #{'payment'.pluralize(count)} " \
                                         "#{count == 1 ? 'is' : 'are'} not completed.", short: "#{name} has unpaid investors",
                                                                                        actions: [["Open #{name}", @ctx.paths.capital_distribution_path(dist)]], key: "distribution_open:#{dist.id}")
      end
    end
  end
end
