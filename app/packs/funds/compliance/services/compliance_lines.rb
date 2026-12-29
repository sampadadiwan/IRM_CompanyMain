# ③ The latest result of every check of some fund packs, as the fund's Compliance tab lists them: urgent first, each with
# its room left and the open item behind it. One fund's packs for the tab (ComplianceDashboard), every fund's for the
# assistants' list_compliance_limits. The number of queries doesn't grow with the packs.
# Worked examples H4, H13, H14, H25 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceLines
  # One check. state: the outcome, except "explained" for a breach an approver accepted (H4)
  Line = Struct.new(:result, :room, :item, :state, keyword_init: true) do
    def overdue? = item.present? && item.overdue?
    delegate :close?, to: :room
  end

  # Urgent first: late breaches, other breaches, what a person must look at, what could not run; then what is accepted,
  # what is close to its limit, and the rest
  ORDER = %w[breach needs_review could_not_check warning explained].freeze

  # fund_packs: already limited to what the reader may see
  def initialize(fund_packs)
    @ids = fund_packs.map(&:id)
  end

  # The latest result per check (highest id, R42; a standing record-time breach first, E13)
  def results
    @results ||= ComplianceResult.current_for(@ids).includes(:compliance_run, :compliance_pack_version).order(:id).to_a
  end

  def all
    @all ||= results.map { |r| line(r) }.sort_by { |l| [rank(l), l.result.check_key, l.result.id] }
  end

  private

  def line(result)
    item = open_items[[result.fund_compliance_pack_id, result.check_key]]
    state = result.outcome == "breach" && item&.explained? ? "explained" : result.outcome
    Line.new(result:, item:, state:, room: ComplianceRoom.new(result, result.compliance_pack_version.check(result.check_key)))
  end

  def rank(line)
    return 0 if line.state == "breach" && line.overdue?
    return ORDER.size + (line.close? ? 1 : 2) if line.state == "pass"

    ORDER.index(line.state) + 1
  end

  # The open item of each check, once for all of them
  def open_items
    @open_items ||= ComplianceRegisterItem.open_items.where(fund_compliance_pack_id: @ids)
                                          .includes(:first_result, :last_result, :approved_result, fund_compliance_pack: :compliance_pack_version)
                                          .index_by { |i| [i.fund_compliance_pack_id, i.check_key] }
  end
end
