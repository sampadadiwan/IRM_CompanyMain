# frozen_string_literal: true

# "Which distributions need something from us?": across the firm's distributions, the ones still waiting to be approved, paid or emailed, with
# how many payments and how much money. One line each; plan_capital_distribution_actions says what can be done about one of them.
#
# Reads only. The newest MAX_READ distributions the user may see are looked at, their payments in ONE grouped aggregate, so the cost does not grow
# with the number of payments listed.
# Worked examples H1, E1 — docs/modules/ai/jarvis/jarvis_distribution_management_design.md
module DistributionReview
  class WorkList
    include Formatting

    MAX_READ = 200
    MAX_LISTED = 50
    WAITING = %w[approval payment emails].freeze

    # @param user [User]
    # @param fund_id [Integer, nil]
    # @param waiting_for [String, nil] one of WAITING
    # @param limit [Integer] how many rows to return, the newest first
    def initialize(user, fund_id: nil, waiting_for: nil, limit: MAX_LISTED)
      @limit = limit
      @user = user
      @fund_id = fund_id
      @waiting_for = waiting_for.presence
    end

    def call
      return { error: "waiting_for must be one of: #{WAITING.join(', ')}" } if @waiting_for && WAITING.exclude?(@waiting_for)

      dists = distributions
      totals = payment_totals(dists)
      rows = dists.filter_map { |dist| row(dist, totals[dist.id] || [0, 0, 0, 0]) }
      { rows: rows.first(@limit), limited: rows.size > @limit || dists.size == MAX_READ, note: note(dists) }.compact
    end

    private

    # Imported distributions are history, and a dealing date's are managed on its own page: neither is work here
    def distributions
      # The scope can join access rights and repeat a row, so it is used as a list of ids
      visible = Pundit.policy_scope(@user, ::CapitalDistribution)
      scope = ::CapitalDistribution.where(id: visible.select(:id), manual_generation: false)
                                   .where.not(id: ::DealingDate.where.not(redemption_distribution_id: nil).select(:redemption_distribution_id))
      scope = scope.where(fund_id: @fund_id) if @fund_id
      scope.includes(:fund).order(distribution_date: :desc, id: :desc).limit(MAX_READ).to_a
    end

    # { distribution id => [payments, not completed, their net payable, completed but not emailed] }
    def payment_totals(dists)
      payments = ::CapitalDistributionPayment.where(capital_distribution_id: dists.map(&:id)).unscope(:order)
      totals = payments.group(:capital_distribution_id)
                       .pluck(:capital_distribution_id, Arel.sql("COUNT(*)"), Arel.sql("SUM(CASE WHEN completed THEN 0 ELSE 1 END)"),
                              Arel.sql("SUM(CASE WHEN completed THEN 0 ELSE net_payable_cents END)"))
                       .to_h { |id, *sums| [id, sums] }
      to_email = to_email_counts(payments.where(capital_distribution_id: dists.select { |dist| dist.approved && dist.send_notification_on_complete }.map(&:id)))
      totals.to_h { |id, sums| [id, [*sums, to_email[id].to_i]] }
    end

    # Skip Doc Gen commitments are never emailed. That flag sits in a wide column, so it is read only for the commitments waiting for an email
    def to_email_counts(payments)
      waiting = payments.where(completed: true, notification_sent: false).group(:capital_distribution_id, :capital_commitment_id).count
      never = ::CapitalCommitment.skip_doc_gen_ids(::CapitalCommitment.where(id: waiting.keys.map(&:last).uniq)).to_set
      waiting.each_with_object(Hash.new(0)) { |((dist_id, commitment_id), count), sums| sums[dist_id] += count unless never.include?(commitment_id) }
    end

    def row(dist, (payments, unpaid, unpaid_cents, to_email))
      waiting = [("approval" unless dist.approved), ("payment" if unpaid.to_i.positive?), ("emails" if to_email.positive?)].compact
      return if waiting.empty? || (@waiting_for && waiting.exclude?(@waiting_for))

      { id: dist.id, distribution: dist.title, fund: dist.fund.name, distribution_date: date(dist.distribution_date), waiting_for: waiting.join(", "),
        net_payable: money(dist.distribution_amount_cents, dist.fund.currency), payments:, payments_not_completed: unpaid.to_i,
        not_completed_amount: money(unpaid_cents, dist.fund.currency), completed_not_emailed: to_email, view_link: distribution_link(dist) }
    end

    def note(dists) = ("Only the newest #{MAX_READ} distributions were looked at" if dists.size == MAX_READ)
  end
end
