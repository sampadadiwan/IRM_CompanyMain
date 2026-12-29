# Headless policy for the Quick Capture popup and the Quick menu's counts
# (openspec/changes/quick-capture-notes-tasks-events/design.md, card ④, D9).
#
#   authorize :quick_capture, :new?
#
# Only decides whether the popup may open at all. What may be *saved*, and on which record, stays
# with TaskPolicy / NotePolicy / EventPolicy on the create actions (design.md D2).
class QuickCapturePolicy < ApplicationPolicy
  # E13 / X7 — fund-side users only; investor (LP) users have their own task rules
  def new?
    fund_side?
  end

  # The Document tab's folder picker for one record
  def document_target?
    fund_side?
  end

  # The Quick view sidebar (a record's latest tasks, notes, documents and upcoming events)
  def quick_view?
    fund_side?
  end

  private

  def fund_side?
    !user.curr_role_investor?
  end
end
