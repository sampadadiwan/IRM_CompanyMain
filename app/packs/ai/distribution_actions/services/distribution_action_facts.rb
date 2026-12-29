# frozen_string_literal: true

# What is true of one capital distribution right now, read once and shared by the plan, the cards and the fingerprint. The definitions are the
# journey's own (WorkflowChecks::CapitalDistribution::Support, DistributionReview::StepInvestors), so a count here is the step bar's count.
#
# Reads only. A distribution can have thousands of payments: everything is a COUNT, a SUM or a pluck of two narrow columns.
class DistributionActionFacts
  include WorkflowChecks::CapitalDistribution::Support

  attr_reader :dist

  # @param dist [CapitalDistribution]
  # @param payment_ids [Array<Integer>, nil] only these payments, for "mark Arora's payment completed"
  def initialize(dist, payment_ids: nil)
    @dist = dist
    @payment_ids = payment_ids
  end

  def currency = dist.fund.currency

  def all_payments = payments(dist)

  def payments_count = @payments_count ||= all_payments.count

  # The payments an action to mark completed would touch
  def unpaid
    scope = payments(dist).where(completed: false)
    @payment_ids ? scope.where(id: @payment_ids) : scope
  end

  # The payments a person named, to be read back to them: [[investor, folio, net payable cents], ...]; [] when none were named
  def named_unpaid(limit)
    @payment_ids ? unpaid.unscope(:order).order(:investor_name, :id).limit(limit).pluck(:investor_name, :folio_id, :net_payable_cents) : []
  end

  def unpaid_count = @unpaid_count ||= unpaid.count

  def unpaid_cents = @unpaid_cents ||= unpaid.sum(:net_payable_cents)

  # Exactly the payments CapitalDistributionPayment#send_notification would email
  def to_email = emailable_payments(dist).where(completed: true, notification_sent: false)

  def to_email_count = @to_email_count ||= to_email.count

  def to_email_investors = @to_email_investors ||= to_email.unscope(:order).distinct.count(:investor_id)

  # Completed later, so left out of an email run started now
  def not_yet_paid_count = @not_yet_paid_count ||= emailable_payments(dist).where(completed: false).count

  # They would be emailed with no notice attached: the mailer attaches approved generated notices only
  def to_email_without_notice
    @to_email_without_notice ||= to_email.where.not(id: generated_notices(dist).where(approved: true).select(:owner_id)).count
  end

  def notices_count = @notices_count ||= generated_notices(dist).count

  def notices_unapproved = @notices_unapproved ||= generated_notices(dist).where(approved: false).count

  def notice_count_due = @notice_count_due ||= emailable_payments(dist).count

  def template? = notice_template?(dist)

  # nil, or why investors are never emailed for this distribution
  def no_email = no_email_reason(dist)

  def everyone_emailed? = all_emailed?(dist)

  def units_waiting = DistributionReview::StepInvestors.new(dist).scope_for("redeem_units")

  # Waiting, but with a unit type the distribution has no price for: the engine skips them
  def units_unpriced_count = @units_unpriced_count ||= WorkflowChecks::CapitalDistribution::RedeemUnits.unpriced_count(units_waiting, dist)

  def units_waiting_count = @units_waiting_count ||= units_waiting.count

  def warnings = @warnings ||= WorkflowChecks::CapitalDistributionWarnings.new(dist).to_a

  # SHA-256 of what the person was shown for this action. Recomputed when they confirm: a different value means a figure, a payment or a
  # recipient changed in between, and nothing is done.
  def fingerprint(action_key)
    Digest::SHA256.hexdigest(DistributionActionProposal.canonical([own_figures, *action_figures(action_key)]))
  end

  private

  def own_figures
    amounts = %i[income_cents cost_of_investment_cents reinvestment_cents gross_amount_cents distribution_amount_cents].map { |column| plain(dist[column]) }
    [dist.id, dist.title, dist.distribution_date&.iso8601, dist.distribution_on, dist.approved ? 1 : 0, dist.send_notification_on_complete ? 1 : 0,
     dist.unit_prices.to_h, *amounts]
  end

  def action_figures(action_key)
    case action_key.to_s
    when "mark_payments_completed" then [rows_of(unpaid)]
    when "email_investors" then [rows_of(to_email), to_email_without_notice]
    when "redeem_units" then [rows_of(units_waiting)]
    when "generate_notices" then [rows_of(emailable_payments(dist)), notices_count]
    else [rows_of(all_payments)]
    end
  end

  # ["12:150000.0", ...]: two narrow columns, whatever the size of the distribution
  def rows_of(scope) = scope.unscope(:order).order(:id).pluck(:id, :net_payable_cents).map { |id, net| "#{id}:#{plain(net)}" }

  # The same text for a Money column read from MySQL, SQLite or memory
  def plain(amount) = amount.to_d.round(2).to_s("F")
end
