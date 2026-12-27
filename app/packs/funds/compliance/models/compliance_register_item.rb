# ⑥ One breach episode for one check on one fund pack. open_key is "1" while open and NULL when
# closed, so the unique index allows exactly one open item per check (E31, R43).
# status: open / in_progress / pending_approval / explained / closed
# closed_reason: cleared / pack_corrected / record_deleted / check_removed / detached / disabled
# reopened_reason: new_name / worse / review_due — why an accepted (explained) item came back
# Accepted breaches: H1–H4, E1–E16 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
# Worked examples H25, H26, E31–E40, X30–X32, E94, H57, E126 — openspec/changes/archive/2026-11-06-fund-compliance-monitoring/business-rules.md
class ComplianceRegisterItem < ApplicationRecord
  STATUSES = %w[open in_progress pending_approval explained closed].freeze
  CLOSED_REASONS = %w[cleared pack_corrected record_deleted check_removed detached disabled].freeze
  CLOSED_LABELS = {
    "cleared" => "Cleared by data", "pack_corrected" => "Pack corrected", "record_deleted" => "Record deleted",
    "check_removed" => "Check removed", "detached" => "Pack detached", "disabled" => "Check disabled"
  }.freeze
  # Why an accepted item came back, as the register filter and badges say it
  REOPENED_LABELS = { "new_name" => "New name", "worse" => "Worsened since approval", "review_due" => "Review date reached" }.freeze

  belongs_to :entity
  belongs_to :fund
  belongs_to :fund_compliance_pack
  belongs_to :first_result, class_name: "ComplianceResult", optional: true
  belongs_to :last_result, class_name: "ComplianceResult", optional: true
  # The result an approver accepted: tonight's names are compared with the names in it (D1)
  belongs_to :approved_result, class_name: "ComplianceResult", optional: true
  belongs_to :assignee, class_name: "User", optional: true

  # The app's Trackable (soft delete + audits + associated audits), auditing changes and deletions only —
  # the row itself records its creation (who/when columns, created_at) (R177, R178)
  include Trackable.new(on: %i[update destroy])

  attr_readonly :entity_id

  validates :status, inclusion: { in: STATUSES }
  validates :closed_reason, inclusion: { in: CLOSED_REASONS }, allow_nil: true
  validates :reopened_reason, inclusion: { in: REOPENED_LABELS.keys }, allow_nil: true
  validate :assignee_in_same_firm

  scope :open_items, -> { where(open_key: "1") }
  scope :closed_items, -> { where(open_key: nil) }
  # Open and not accepted: what every "open" and "overdue" count, the escalation and the fund calendar use
  # (H4, E6, E16). An explained item keeps its open_key, so the check still has one item (D2)
  scope :needs_action, -> { open_items.where.not(status: "explained") }

  # Register grid (RansackTable). Display values come from ComplianceRegisterItemDecorator, which
  # shows the check name, badges and links under the same keys so sorting still uses the columns.
  STANDARD_COLUMNS = {
    "Fund; text-col" => "fund_name; text-col",
    "Pack; text-col" => "pack_name; text-col",
    "Check; text-col" => "check_key; text-col",
    "Opened; date-col" => "opened_on; date-col",
    "Fix by; date-col" => "fix_by; date-col",
    "Assigned to; text-col" => "assignee_first_name; text-col",
    "Status; text-col" => "status; text-col"
  }.freeze

  # Filterable fields offered as optional grid columns (not shown by default)
  ADDITIONAL_COLUMNS = {
    "Escalated; date-col" => "escalated_on; date-col",
    "Review on; date-col" => "review_on; date-col",
    "Reopened because; text-col" => "reopened_reason; text-col",
    "Closed; date-col" => "closed_on; date-col",
    "Closed Reason; text-col" => "closed_reason; text-col"
  }.freeze

  # The Explained tab: the review date in place of the fix-by date, which no longer applies
  EXPLAINED_COLUMNS = STANDARD_COLUMNS.except("Fix by; date-col", "Status; text-col")
                                      .merge("Review on; date-col" => "review_on; date-col", "Status; text-col" => "status; text-col").freeze

  COLUMN_HELP = {
    "actions" => "Open the breach: who fails, why, and what you can do",
    "fund_name" => "The fund whose nightly run failed this check",
    "pack_name" => "The rule pack the check belongs to (e.g. SEBI — AIF, or your fund agreement pack)",
    "check_key" => "The check that failed. One item covers the whole breach episode: it stays one row while the check keeps failing",
    "opened_on" => "Date of the first failing run of this episode",
    "fix_by" => "The day it opened, or came back, plus the check's time to fix. Past this date the item is overdue and the owner and approvers are told once",
    "assignee_first_name" => "Who is working on it. Assigning emails them",
    "status" => "Open → In progress (assigned) → Pending approval (explanation sent) → Explained, or Closed when a run passes",
    "escalated_on" => "The day the owner and approvers were told it is overdue",
    "review_on" => "For an accepted breach: the day it comes back, so someone looks again",
    "reopened_reason" => "Why an accepted breach came back: a new name fails, an accepted one got worse, or its review date arrived",
    "closed_on" => "The day it closed",
    "closed_reason" => "Why it closed — most often Cleared by data, when a run passed"
  }.freeze

  # Pack name for filtering and sorting (fund pack → pack), as a subquery so no join changes the rows
  ransacker :pack_name do
    Arel.sql("(SELECT compliance_packs.name FROM fund_compliance_packs JOIN compliance_packs " \
             "ON compliance_packs.id = fund_compliance_packs.compliance_pack_id " \
             "WHERE fund_compliance_packs.id = compliance_register_items.fund_compliance_pack_id)")
  end

  # Overdue = needs action and past fix-by (same rule as #overdue?), so the filter matches the badge (E6)
  ransacker :overdue, type: :boolean do
    Arel.sql("(CASE WHEN compliance_register_items.open_key = '1' AND compliance_register_items.status <> 'explained' AND compliance_register_items.fix_by < CURRENT_DATE THEN 1 ELSE 0 END)")
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[check_key closed_on closed_reason escalated_on fix_by opened_on overdue pack_name reopened_reason review_on status].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[assignee fund]
  end

  def open?
    open_key == "1"
  end

  def closed?
    !open?
  end

  def explained?
    status == "explained"
  end

  # Open and not accepted (the row's version of .needs_action)
  def needs_action?
    open? && !explained?
  end

  # Close with a reason (cleared, pack_corrected, …); frees the open_key for a new episode (E37)
  # E19: an explanation still waiting for an approver is withdrawn with it
  def close!(reason, on: Time.zone.today, result: nil)
    waiting = pending_explanation if status == "pending_approval"
    transaction do
      update!(status: "closed", closed_reason: reason, closed_on: on, open_key: nil, last_result: result || last_result)
      waiting&.drop!("#{closed_label}: the breach is closed")
    end
  end

  # An accepted item comes back (H1, H3, E1): it gets a new time to fix from today and can be escalated again
  # (E7), and keeps the date it was first opened. Only an explained item can reopen, checked under a row lock,
  # so the run and the morning job together, or a job run twice, reopen it once (E9). Returns true if it did.
  def reopen!(reason, on: Time.zone.today, days: nil)
    with_lock do
      next false unless explained?

      update!(status: "open", reopened_reason: reason, reopened_worse: reason == "worse", escalated_on: nil,
              fix_by: on + (days || time_to_fix_days).days)
      true
    end
  end

  def time_to_fix_days
    days = check&.dig("time_to_fix_days")
    days.nil? ? ComplianceRegisterUpdater::DEFAULT_TIME_TO_FIX : days.to_i
  end

  # Past the fix-by date (the day after it, not on it — E35, E36, E38). An accepted item is never overdue (E6)
  def overdue?(on = Time.zone.today)
    needs_action? && fix_by.present? && on > fix_by
  end

  def closed_label
    CLOSED_LABELS[closed_reason]
  end

  def check
    fund_compliance_pack.compliance_pack_version&.check(check_key) ||
      first_result&.compliance_pack_version&.check(check_key)
  end

  def check_name
    check&.dig("name") || check_key.humanize
  end

  # "New: Arun Mehta", "Worse: Acme Foods" or "Review date reached" — why an accepted item came back
  def reopened_text
    return nil if reopened_reason.nil?

    changes = ComplianceFailures.new(last_result, check).changes_since(approved_result) if reopened_reason != "review_due" && last_result && approved_result
    changes&.text || REOPENED_LABELS[reopened_reason]
  end

  # One digest line about this item: it goes only to readers who can see the fund, and opens the item (H11, X10)
  def digest_note(text)
    { "text" => text, "fund_id" => fund_id, "path" => Rails.application.routes.url_helpers.compliance_register_item_path(self) }
  end

  # Pending explanation request, if any
  def pending_explanation
    ComplianceRequest.find_by(target_type: "ComplianceRegisterItem", target_id: id, kind: "explanation", status: "pending")
  end

  private

  def assignee_in_same_firm
    return if assignee.nil? || assignee.entity_id == entity_id

    errors.add(:assignee, "must be a user of your firm")
  end
end
