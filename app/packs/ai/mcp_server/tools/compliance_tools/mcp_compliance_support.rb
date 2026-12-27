# frozen_string_literal: true

# What the five compliance lookups share: who may use them, and how a run date, a link and an amount are written. The rows,
# names, room and states come from the services behind the compliance screens; nothing is worked out here, and
# no lookup changes, approves or explains anything.
#
# @see openspec/changes/compliance-trust-and-daily-use/design.md (card ⑨)
module McpComplianceSupport
  include McpListToolSupport
  include McpFixedListSupport

  # Never said by a lookup: that a fund is compliant (E51). This goes back with every answer about results
  REMINDER = "This says what was checked and when. It does not show that a fund is compliant."

  # X18, X19 — the `compliance` area reads the switches; an investor or an advisor can hold those too, so the screens' own
  # rule decides as well. A tool that isn't offered can't be called by name either
  def accessible_by?(user) = ComplianceAccess.viewer?(user)

  # The rows this user sees on the screens (X20)
  def compliance_rows(user, model) = Pundit.policy_scope!(user, model)

  # X17 — an unknown value is refused, naming the allowed ones, never read as "everything"
  def unknown_value(name, value, allowed)
    "#{name} must be one of: #{allowed.join(', ')}" if value.present? && allowed.exclude?(value.to_s)
  end

  # E52 — the day of the run a figure comes from, and whether that is too long ago (ComplianceRun.stale?'s rule), looked up
  # once for all the funds of an answer
  # @return [Hash{Integer => Boolean}] fund id → out of date
  def out_of_date(fund_ids)
    last = ComplianceRun.succeeded.where(fund_id: fund_ids).group(:fund_id).maximum(:finished_at)
    fund_ids.index_with { |id| last[id].nil? || last[id] < ComplianceRun::STALE_AFTER.ago }
  end

  def check_label(row) = { check: row.check_name, check_key: row.check_key }
end
