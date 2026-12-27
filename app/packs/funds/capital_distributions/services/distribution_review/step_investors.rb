# frozen_string_literal: true

# Which investors a failing capital distribution step is waiting on, named by the same helpers its check counts with
# (WorkflowChecks::CapitalDistribution::Support), so the names and the check's count come from one definition.
# The check says "2 of 3 investors emailed"; this says who.
#
#   DistributionReview::StepInvestors.new(dist).for("capital_distribution.email_investors")
#   # => { investors: [{ investor: "Ravi Shah", folio_id: "GA-1", view_link: "/capital_distribution_payments/9131" }], more: 1 }
#
# Reads only, two queries a step: a 5,000-payment distribution costs what a 40-payment one does.
# Worked examples H1, H3, H4, E6 — docs/modules/ai/support_assistant_plans/distributions.md § 7
module DistributionReview
  class StepInvestors
    include WorkflowChecks::CapitalDistribution::Support
    include Formatting

    # check key (without "capital_distribution.") → the payments or commitments the step is waiting on
    SCOPES = {
      "create_payments" => :missing_commitments,
      "generate_notices" => :without_notice,
      "approve_notices" => :notice_not_approved,
      "complete_payments" => :not_completed,
      "email_investors" => :not_emailed,
      "redeem_units" => :without_units
    }.freeze

    def initialize(dist)
      @dist = dist
    end

    # @param check_key [String] "capital_distribution.email_investors"
    # @return [Hash, nil] nil for a step that is not about investors (approve distribution, reviews, the sign-off)
    def for(check_key)
      method = SCOPES[check_key.to_s.delete_prefix(CapitalDistributionJourneySetup::KEY_PREFIX)]
      return unless method

      # E3, E4 — an upload distribution's missing payments are rows of a file, not commitments: the step's own message says it
      return if method == :missing_commitments && !generated?

      link = method == :missing_commitments ? :commitment_link : :payment_link
      names = first_names(send(method), link)
      # D-G5 — the payments that cannot redeem because their unit type has no price are named apart: pressing
      # Redeem Units does not finish them
      names = names.merge(no_unit_price: unpriced_count) if method == :without_units && unpriced_count.positive?
      names
    end

    # The payments (or commitments) a step waits on, all of them, for a caller that counts or lists them itself
    # @param step [String] a key of SCOPES
    # @return [ActiveRecord::Relation]
    def scope_for(step) = send(SCOPES.fetch(step))

    private

    # The same test CreatePayments#generated? makes
    def generated? = @dist.generate_payments && !@dist.distribution_on_upload?

    # E6 — the commitments CreatePayments counts as missing: those the fund had when the distribution was created
    def missing_commitments
      @dist.fund.capital_commitments.where(created_at: ..@dist.created_at)
           .where.not(id: payments(@dist).select(:capital_commitment_id))
    end

    # H1 — GenerateNotices: emailable payments with no generated notice
    def without_notice
      emailable_payments(@dist).where.not(id: generated_notices(@dist).select(:owner_id))
    end

    # ApproveNotices: payments owning a generated notice not yet approved
    def notice_not_approved
      payments(@dist).where(id: generated_notices(@dist).where(approved: false).select(:owner_id))
    end

    # H3 — CompletePayments
    def not_completed = payments(@dist).where(completed: false)

    # H4 — EmailInvestors: emailable payments not yet emailed
    def not_emailed = emailable_payments(@dist).where(notification_sent: false)

    # D-G5 — how many of the payments waiting on units have a unit type with no positive price in the distribution
    def unpriced_count
      # Exact unit-type comparison (B2 decision 10), done by the check so the two counts cannot differ
      @unpriced_count ||= WorkflowChecks::CapitalDistribution::RedeemUnits.unpriced_count(without_units, @dist)
    end

    # RedeemUnits: completed payments with a face value and a unit type, and no fund units
    def without_units
      redeemable = payments(@dist).where(completed: true).where("capital_distribution_payments.cost_of_investment_with_fees_cents > 0")
                                  .joins(:capital_commitment).where.not(capital_commitments: { unit_type: [nil, ""] })
      units = ::FundUnit.where(owner_type: "CapitalDistributionPayment", owner_id: redeemable.select(:id))
      waiting = payments(@dist).where(id: redeemable.select(:id)).where.not(id: units.select(:owner_id))
      # As the check: not those redeemed before a transfer
      waiting.where.not(id: TransferredUnits.for_distribution_payments(waiting).settled)
    end
  end
end
