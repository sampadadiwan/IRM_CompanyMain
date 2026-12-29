# frozen_string_literal: true

# "Who has no notice?", "whose bank account is missing?": the payments of one distribution a step is waiting on, listed in full with a count.
# DiagnoseCapitalDistribution names five; this names up to a hundred. The definitions are the step bar's (StepInvestors) and the readiness
# warnings' (WorkflowChecks::CapitalDistributionWarnings), so the count is the same everywhere.
#
# Reads only. Worked examples H2, E2 — docs/modules/ai/jarvis/jarvis_distribution_management_design.md
module DistributionReview
  class PaymentGaps
    include WorkflowChecks::CapitalDistribution::Support
    include Formatting

    STEPS = { "no_notice" => "generate_notices", "notice_not_approved" => "approve_notices", "not_completed" => "complete_payments",
              "not_emailed" => "email_investors", "units_not_redeemed" => "redeem_units" }.freeze
    GAPS = (STEPS.keys + %w[no_bank_account bank_change_not_confirmed nobody_to_email]).freeze
    DEFAULT_LIMIT = 50
    MAX_LIMIT = 100

    # @param user [User]
    # @param dist [::CapitalDistribution] already found in the user's scope
    def initialize(user, dist)
      @user = user
      @dist = dist
    end

    # @param gap [String] one of GAPS
    def call(gap, limit: nil)
      return { error: "gap must be one of: #{GAPS.join(', ')}" } unless GAPS.include?(gap)

      scope = STEPS.key?(gap) ? StepInvestors.new(@dist).scope_for(STEPS[gap]) : send(gap)
      scope = scope.where(id: Pundit.policy_scope(@user, ::CapitalDistributionPayment).select(:id))
      total = scope.unscope(:order).count
      cap = limit.present? ? limit.to_i.clamp(1, MAX_LIMIT) : DEFAULT_LIMIT
      rows = scope.unscope(:order).order(:investor_name, :id).limit(cap).pluck(:id, :investor_name, :folio_id, :net_payable_cents, :completed)
      { distribution: @dist.title, gap:, total_count: total, limited: total > rows.size,
        rows: rows.map { |id, name, folio, net, completed| { investor: name, folio_id: folio, net_payable: money(net, @dist.fund.currency), completed:, view_link: payment_link(id) } } }
    end

    private

    def paid_kycs = ::CapitalCommitment.where(id: payments(@dist).select(:capital_commitment_id)).select(:investor_kyc_id)

    def with_kycs(kycs) = payments(@dist).where(capital_commitment_id: ::CapitalCommitment.where(investor_kyc_id: kycs).select(:id))

    def no_bank_account = with_kycs(::InvestorKyc.where(id: paid_kycs, bank_account_number: [nil, ""]).select(:id))

    def bank_change_not_confirmed = with_kycs(::BankDetailChange.awaiting.where(investor_kyc_id: paid_kycs).select(:investor_kyc_id))

    def nobody_to_email
      ids = emailable_payments(@dist).unscope(:order).distinct.pluck(:investor_id)
      told = ::Investor.subscriber_ids(::Investor.where(id: ids).to_a, @dist.fund, tag: "Distribution")
      emailable_payments(@dist).where(investor_id: ids - told)
    end
  end
end
