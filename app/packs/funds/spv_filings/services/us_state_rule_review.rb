# ③ Records that a lawyer has checked a state rule. The terms don't change, so filings dated by the old row move to the
# reviewed one with their dates untouched. Worked example E28 — openspec/changes/us-spv-filings/business-rules.md
class UsStateRuleReview
  def self.call(rule, user)
    today = Time.zone.today
    # Only one row per state and day: a rule that starts today is marked in place (the audit keeps who and when)
    return rule.tap { |r| r.update!(legal_reviewed_on: today) } if rule.effective_from >= today

    UsStateFilingRule.transaction do
      reviewed = rule.dup
      reviewed.update!(effective_from: today, legal_reviewed_on: today, created_by: user)
      SpvFiling.where(rule_id: rule.id).update_all(rule_id: reviewed.id)
      reviewed
    end
  end
end
