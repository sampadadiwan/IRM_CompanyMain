class CapitalCallPolicy < FundBasePolicy
  include WorkflowablePolicyMethods # journey?, assign_workflow?
  # M13 (OWASP 2026-11) K9 / K11 — maker–checker: maker_checker_allows?, awaiting_second_approver?, request_approval?
  include MakerCheckerPolicyMethods

  # The Workflow tab, loaded when opened: shown to whoever may assign a workflow (WorkflowablePolicyMethods)
  def workflow_tab?
    assign_workflow?
  end

  # H18 — capital calls are staff-only records: no LP screen, mobile endpoint or MCP answer is meant to list
  # them. FundBasePolicy's investor branch would list every one in a fund the LP can see, so an investor
  # persona (an LP, an advisor switched to investor) gets none. The RM branch is FundBasePolicy's, unchanged.
  # Tests H18-3, H18-X1 — features/security/lp_staff_only_fund_lists.feature
  class Scope < FundBasePolicy::Scope
    def resolve
      # Investor persona (but not an RM, who keeps FundBasePolicy's RM branch): nothing
      return scope.none if user.curr_role_investor? && !user.has_cached_role?(:rm)

      # Staff, RMs and support: FundBasePolicy's scope, as before
      super
    end
  end

  def index?
    user.enable_funds
  end

  def create?
    permissioned_employee?(:create)
  end

  def show?
    permissioned_employee?
  end

  # The stats cards frame is part of the show page, so the same people can load it
  def stats?
    show?
  end

  def new?
    create?
  end

  # The live allocation on the new-call form: whoever can create the call (capital-call-excluded-investors X6, X7)
  def allocation_preview?
    create?
  end

  # The Allocation tab is part of the show page (X8)
  def allocation?
    show?
  end

  def update?
    permissioned_employee?(:update)
  end

  # H12 / X3 / X10 (M13) — with the firm's maker–checker setting on, a preparer of the call can't approve it; every
  # path (button, URL, JSON API, bulk) asks this one method. Setting off (the default): exactly as before.
  def approve?
    !record.approved && update? && user.has_cached_role?(:approver) && maker_checker_allows?
  end

  def unapprove?
    record.approved && update? && user.has_cached_role?(:approver)
  end

  def edit?
    update?
  end

  FORMULA_FEE_REFUSED = "Formula fees can only be changed by CapHive support".freeze

  # EV1 (docs/security/eval_entry_points_fixes.md) — a call fee whose STORED formula flag is on keeps Ruby in its
  # notes, evaluated for every remittance. Only CapHive support may change those notes or delete the fee; everyone
  # who may update the call keeps editing normal fees. The stored flag decides, never the submitted one (non-support
  # users cannot send `formula` anyway). Paths: EV1-X1 (screen), EV1-X2 (JSON PATCH), EV1-X3 (delete), EV1-H1, EV1-H2.
  # @param fees_attributes [Array<Hash>, Hash] the submitted call_fees_attributes (form hash or JSON array)
  def change_formula_fees?(fees_attributes)
    # EV1-H2 — support may change any fee
    return true if user.support?

    # Form posts send { "0" => {...} }, JSON clients an array: read both as a list of fee hashes
    fees = fees_attributes.respond_to?(:values) ? fees_attributes.values : Array(fees_attributes)
    ids = fees.filter_map { |fee| fee["id"].presence&.to_i }
    return true if ids.empty?

    # The stored notes of this call's formula fees among the submitted ids (one query, two columns)
    stored = CallFee.where(id: ids, capital_call_id: record.id, formula: true).pluck(:id, :notes).to_h
    return true if stored.empty?

    fees.none? do |fee|
      id = fee["id"].presence&.to_i
      next false unless stored.key?(id)

      # EV1-X3 — deleting a formula fee
      next true if ActiveModel::Type::Boolean.new.cast(fee["_destroy"])

      # EV1-X1 / EV1-X2 — notes sent and different from the stored text (line endings and nil/"" do not count, so
      # a form that echoes the unchanged formula back is not refused)
      fee.key?("notes") && normalize_formula_notes(fee["notes"]) != normalize_formula_notes(stored[id])
    end
  end

  def recompute_fees?
    update?
  end

  # Actions › Generate Remittances: creates the missing remittances of a generated call. Upload calls have
  # no generator, so the item is hidden and a direct request is refused (X6, X7); view-only users and other
  # firms are refused by update? (X13, X15). openspec/changes/capital-call-journey-fixes/business-rules.md
  def generate_remittances?
    update? && record.call_basis != "Upload"
  end

  def generate_docs?
    !record.approved && update?
  end

  def allocate_units?
    record.approved && record.unit_prices.present? && update?
  end

  def destroy?
    permissioned_employee?(:destroy)
  end

  def reminder?
    update? && record.approved
  end

  def notify?
    update? && record.approved
  end

  def run_agent?
    permissioned_employee?(:update)
  end

  # The Reconciliation tab's results frame: the tab is only on the page for those who can run the agent
  def reconciliation?
    run_agent?
  end

  # Confirming/reassigning a reconciliation deposit is the same permission as running the
  # agent itself — both create a CapitalRemittancePayment on this call's behalf.
  def confirm_reconciliation_deposit?
    run_agent?
  end

  # plaid-bank-feed (E44, E45) — a bank feed row's source deposit: whoever sees the call's reconciliation results
  def bank_feed_deposit?
    reconciliation?
  end

  def reassign_reconciliation_deposit?
    run_agent?
  end

  def confirm_all_exact_reconciliation_deposits?
    run_agent?
  end

  # Undoing a reconciliation payment deletes a CapitalRemittancePayment, so it needs the same
  # destroy permission the payment's own controller checks, not just run/update.
  def undo_reconciliation_deposit?
    run_agent? && permissioned_employee?(:destroy)
  end

  private

  # EV1 — compare formula text as stored: CRLF from a browser and a blank value are the same as LF and nil
  def normalize_formula_notes(text)
    text.to_s.gsub("\r\n", "\n").strip
  end
end
