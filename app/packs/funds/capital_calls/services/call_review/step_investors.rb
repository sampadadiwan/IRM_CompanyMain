# frozen_string_literal: true

# Which investors a failing capital call step is waiting on, named by the same helpers its check counts with
# (WorkflowChecks::CapitalCall::Support), so the names and the check's count come from one definition.
# The check says "2 notices not yet sent"; this says who (design D5).
#
#   CallReview::StepInvestors.new(call).for("capital_call.send_notices")
#   # => { investors: [{ investor: "Ravi Shah", folio_id: "GA-1", view_link: "/capital_remittances/9131" }], more: 1 }
#
# Reads only, two queries a step: a 5,000-remittance call costs what a 40-remittance one does.
# Worked examples H1, E5, E11 — openspec/changes/add-support-assistant-capital-calls/business-rules.md
module CallReview
  class StepInvestors
    include WorkflowChecks::CapitalCall::Support
    include Formatting

    # check key (without "capital_call.") → the remittances or commitments the step is waiting on
    SCOPES = {
      "create_remittances" => :missing_commitments,
      "generate_notices" => :without_notice,
      "approve_notices" => :notice_not_approved,
      "send_notices" => :notice_not_sent,
      "collect_payments" => :not_paid,
      "verify_remittances" => :not_verified,
      "allocate_units" => :without_units
    }.freeze

    def initialize(call)
      @call = call
    end

    # @param check_key [String] "capital_call.send_notices"
    # @return [Hash, nil] nil for a step that is not about investors (approve call, reviews, the template)
    def for(check_key)
      method = SCOPES[check_key.to_s.delete_prefix("capital_call.")]
      return unless method

      # H6 — an upload call's missing remittances are rows of a file, not commitments: the step's own message says it
      return if method == :missing_commitments && @call.call_basis == "Upload"

      link = method == :missing_commitments ? :commitment_link : :remittance_link
      first_names(send(method), link)
    end

    private

    # The commitments CreateRemittances counts as missing
    def missing_commitments = @call.missing_remittance_commitments

    # E5 — notifiable remittances with no generated notice (GenerateNotices)
    def without_notice
      notifiable_remittances(@call).where.not(id: generated_notices(@call).select(:owner_id))
    end

    # ApproveNotices: remittances owning a generated notice not yet approved
    def notice_not_approved
      remittances(@call).where(id: generated_notices(@call).where(approved: false).select(:owner_id))
    end

    # H1 — SendNotices
    def notice_not_sent = notifiable_remittances(@call).where(notification_sent: false)

    # CollectPayments, with its 10-cent tolerance
    def not_paid
      remittances(@call).where("collected_amount_cents < call_amount_cents + other_fee_cents - ?",
                               WorkflowChecks::CapitalCall::CollectPayments::TOLERANCE_CENTS)
    end

    # VerifyRemittances
    def not_verified = remittances(@call).where(verified: false)

    # AllocateUnits: verified remittances without units
    def without_units
      verified = remittances(@call).where(verified: true)
      waiting = verified.where.not(id: ::FundUnit.where(owner_type: "CapitalRemittance", owner_id: verified.select(:id)).select(:owner_id))
      # As the check: not those whose units came with a transfer
      waiting.where.not(id: TransferredUnits.for_remittances(waiting).settled)
    end
  end
end
