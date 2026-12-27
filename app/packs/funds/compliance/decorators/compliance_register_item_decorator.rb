# Register grid cells: the same keys as ComplianceRegisterItem::STANDARD_COLUMNS, so sorting uses the
# real columns while the cell shows the check name, badges and links.
class ComplianceRegisterItemDecorator < ApplicationDecorator
  def fund_name
    h.link_to object.fund.name, h.fund_path(object.fund, tab: "compliance-tab")
  end

  def pack_name
    object.fund_compliance_pack.pack_name
  end

  def check_key
    h.link_to object.check_name, h.compliance_register_item_path(object)
  end

  # Fix-by date with an Overdue badge once it has passed (E35)
  def fix_by
    return "—" if object.fix_by.nil?

    parts = [h.l(object.fix_by)]
    parts << h.cmp_badge("Overdue", "danger", :overdue) if object.overdue?
    h.safe_join(parts, " ")
  end

  def assignee_first_name
    object.assignee&.full_name || "—"
  end

  def status
    h.safe_join([h.cmp_item_status_badge(object), h.cmp_reopened_badge(object)].compact, " ")
  end

  # Accepted before review dates existed: says so rather than showing a blank (E10)
  def review_on
    return h.l(object.review_on) if object.review_on

    object.explained? ? "No review date" : "—"
  end

  def reopened_reason
    ComplianceRegisterItem::REOPENED_LABELS[object.reopened_reason] || "—"
  end
end
