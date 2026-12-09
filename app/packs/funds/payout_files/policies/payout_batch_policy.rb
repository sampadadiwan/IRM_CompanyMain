# frozen_string_literal: true

# ⑥ ⑦ Who may see, download, cancel and complete payout batches. Every rule delegates to the distribution's own
# policy (CapitalDistributionPolicy), so payout files follow the same people as the distribution; US servers only.
# openspec/changes/distribution-payout-files/design.md (card ⑦ "Policy")
# Worked examples H22, E71–E73, X30, X31, X33, X34 — openspec/changes/distribution-payout-files/business-rules.md
class PayoutBatchPolicy < FundBasePolicy
  # The tooltip / refusal text for each reason the download is not offered (E71, E72, E73)
  REFUSALS = {
    not_approved: "Approve the distribution before downloading a payout file",
    no_format: "Set up this fund's payout file format first",
    awaiting: "This fund's payout file format is awaiting confirmation"
  }.freeze

  # X31 — only batches of distributions the user may see; never another firm's
  class Scope < FundBasePolicy::Scope
    def resolve
      scope.where(entity_id: user.entity_id, capital_distribution_id: Pundit.policy_scope!(user, CapitalDistribution).select(:id))
    end
  end

  # X30 — the tab, a batch and its stored file: whoever may change the distribution
  def index?
    PayoutFileFormat.site_enabled? && distribution_policy.update?
  end

  def show?
    index? && record.entity_id == user.entity_id
  end

  def download?
    show?
  end

  # H22 — the preview and the download: also approved, with an active format (E71–E73, X33, X34)
  def new?
    index? && refusal_reason.nil?
  end

  def create?
    new?
  end

  # H21, X29 — [P3] a cancel may be asked of an open batch. X28, E99 — one that has closed since (every payment
  # completed) is refused by PayoutBatch#cancel! with its reason, so the popup can say why.
  def cancel?
    show? && record.persisted? && record.open?
  end

  # H21, X28 — the Cancel Batch button: an open batch with something left to pay
  def offer_cancel?
    cancel? && !record.closed?
  end

  # H25, H26, X35 — [P3] who may complete the distribution's payments, on an open batch with something left to complete
  def complete?
    show? && record.persisted? && record.open? && !record.closed? && distribution_policy.payments_completed?
  end

  # Why the download is not offered: :not_approved, :no_format or :awaiting (nil when it is, or when the user may not
  # change the distribution at all — that is a plain refusal)
  def refusal_reason
    return nil unless index?
    return :not_approved unless distribution.approved

    return :no_format if payout_format.nil?

    :awaiting unless payout_format.active?
  end

  def refusal_message
    REFUSALS[refusal_reason]
  end

  # The fund's format, read once per policy
  def payout_format
    return @payout_format if defined?(@payout_format)

    @payout_format = PayoutFileFormat.find_by(fund_id: distribution.fund_id)
  end

  private

  def distribution
    record.capital_distribution
  end

  def distribution_policy
    @distribution_policy ||= CapitalDistributionPolicy.new(user, distribution)
  end
end
