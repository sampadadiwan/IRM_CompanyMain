# ⑤ One check outcome — append-only. The only column ever updated is superseded_reason, once (R14).
# outcome: pass / breach / warning / needs_review / could_not_check
# Worked examples H20, E20, X66, H57, X67 — openspec/changes/archive/2026-11-06-fund-compliance-monitoring/business-rules.md
class ComplianceResult < ApplicationRecord
  OUTCOMES = %w[pass breach warning needs_review could_not_check].freeze

  belongs_to :entity
  belongs_to :compliance_run
  belongs_to :fund_compliance_pack
  belongs_to :compliance_pack_version

  attr_readonly :entity_id

  validates :outcome, inclusion: { in: OUTCOMES }
  validates :check_key, presence: true

  # The result each check stands at now, one per check and attachment: the latest one, except that a breach found
  # when a record was made stands while its item is open, whatever later records did (E13, D11). The open item's
  # last result is that breach, so this is two queries however many checks there are.
  # fund_pack_ids: an array of FundCompliancePack ids
  def self.current_for(fund_pack_ids)
    return none if fund_pack_ids.empty?

    latest = where(fund_compliance_pack_id: fund_pack_ids, superseded_reason: nil).group(:fund_compliance_pack_id, :check_key).maximum(:id)
    standing = ComplianceRegisterItem.open_items.where(fund_compliance_pack_id: fund_pack_ids).joins(:last_result)
                                     .where.not(compliance_results: { subject_id: nil })
                                     .pluck(:fund_compliance_pack_id, :check_key, :last_result_id)
    standing.each { |fp_id, key, result_id| latest[[fp_id, key]] = result_id if latest.key?([fp_id, key]) }
    where(id: latest.values)
  end

  # Passes that may be close to a maximum: 90% of the limit or more is used. SQL only narrows the rows to read;
  # ComplianceRoom decides, because it knows a maximum from a minimum (E31)
  scope :maybe_close, lambda {
    where(outcome: "pass").where("limit_value > 0 AND figure <= limit_value AND figure >= limit_value * ?", ComplianceRoom::CLOSE_AT)
  }

  # Results are a historical record — never rewritten (E20, X66)
  before_update :only_superseded_reason_changes
  before_destroy { throw :abort }

  def working_hash
    if working.is_a?(Hash)
      working
    else
      (working.present? ? JSON.parse(working) : {})
    end
  end

  def superseded?
    superseded_reason.present?
  end

  # "Superseded — pack correction" once, never cleared (X67)
  def supersede!(reason = "pack_correction")
    return if superseded?

    update_columns(superseded_reason: reason, updated_at: Time.current)
  end

  delegate :run_date, to: :compliance_run

  def message
    working_hash["message"]
  end

  private

  def only_superseded_reason_changes
    allowed = %w[superseded_reason updated_at]
    return if (changed - allowed).empty? && superseded_reason_was.nil?

    raise ActiveRecord::ReadOnlyRecord, "Compliance results are append-only"
  end
end
