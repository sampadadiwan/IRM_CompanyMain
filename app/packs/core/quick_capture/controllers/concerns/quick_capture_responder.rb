# How the existing create actions answer a save from the Quick Capture popup
# (openspec/changes/quick-capture-notes-tasks-events/design.md, card ⑥, D2, D8).
#
# The popup's tabs post to tasks_path, notes_path, events_path and documents_path with quick=1. The create action
# runs exactly as it always has - same params, policy, validations, callbacks and emails - and
# only its *response* changes:
#   saved    → turbo stream: page alert "Task added to <record> · View"; the popup closes itself
#              (event_modal_controller closes on a successful submit)
#   invalid  → turbo stream: the tab's fields re-rendered with errors (422); the popup stays open
#   refused  → turbo stream: the refusal in the popup's slot under the chip (422); popup stays open
# Requests without quick=1 are untouched.
module QuickCaptureResponder
  extend ActiveSupport::Concern

  # The kind of item each including controller saves
  QUICK_CAPTURE_KINDS = { "tasks" => :task, "notes" => :note, "events" => :event,
                          "documents" => :document }.freeze

  included do
    # Declared in the including controller, so Rails tries it before WithAuthentication's
    # deny_access; it hands everything that isn't a quick popup save straight back to deny_access.
    rescue_from Pundit::NotAuthorizedError, with: :quick_capture_not_authorized
  end

  private

  # A save sent by the popup: the quick=1 flag, answered as a turbo stream
  def quick_capture_request?
    params[:quick] == "1" && request.format.turbo_stream?
  end

  # H1, H2, H3, H10 — the page alert with a View button, then the popup closes on submit-end success
  def respond_quick_saved(record, kind)
    owner = quick_capture_linked_record(record, kind)
    # flash.now, not a notice local: layouts/_alerts styles :success green and pins the View
    # button to it (FlashAlertsHelper#default_action_target reads the flash)
    flash.now[:success] = if owner
                            t("quick_capture.saved.#{kind}", record: owner.to_s)
                          else
                            t("quick_capture.saved.#{kind}_personal")
                          end
    flash_action(t("quick_capture.view"), polymorphic_path(record), now: true)
    render "quick_captures/saved", formats: [:turbo_stream]
  end

  # X4, X8 — the tab's fields again, with the record's errors; an earlier refusal is cleared
  def respond_quick_invalid(record, kind)
    fields = turbo_stream.replace("quick_capture_#{kind}_fields",
                                  partial: "quick_captures/#{kind}_fields", locals: { kind => record })
    render turbo_stream: [fields, turbo_stream.update("quick_capture_refusal", "")], status: :unprocessable_content
  end

  # X1, X2, X5, X6 — a policy refused the linked record. Quick saves say so inside the popup, under
  # the chip, with the way out; every other request keeps the app-wide access-denied handling.
  # Works whether the refusal is about the new item (tasks, notes) or about the record itself
  # (EventsController#find_owner authorizes the owner before any event is built).
  def quick_capture_not_authorized(exception)
    kind = QUICK_CAPTURE_KINDS[controller_name]
    return deny_access(exception) unless quick_capture_request? && kind

    respond_quick_refused(quick_capture_refusal(exception.record, kind))
  end

  # A refusal in the popup's slot under the linked record; the popup stays open as the user left it
  def respond_quick_refused(message)
    render turbo_stream: turbo_stream.update("quick_capture_refusal",
                                             helpers.tag.div(message, class: "alert alert-danger py-2 small mx-4 mt-3 mb-0",
                                                                      role: "alert")),
           status: :unprocessable_content
  end

  # X1 names the record ("You can view Beta Fund but can't add tasks to it") - but only when the
  # user can open it. X2 / X5 / X6: a tampered request aimed at another firm's record, or one the
  # user has no access to, gets a message that neither names it nor claims it is viewable.
  def quick_capture_refusal(refused, kind)
    owner = quick_capture_linked_record(refused, kind)
    return t("quick_capture.refused.#{kind}_personal") unless owner
    return t("quick_capture.refused.#{kind}_hidden") unless Pundit.policy(current_user, owner)&.show?

    t("quick_capture.refused.#{kind}", record: owner.to_s)
  end

  # The record a task / note / event / document is linked to - or, for a refusal about a record itself, that
  # record. nil for a personal item: a task or note owned by its author, or an event on the firm
  # calendar (an event owned by the user's entity). A task or note on the company is linked to it
  # (E22: "Task added to Caphive Demo GP").
  # `kind` tells the new item from the record it goes on: a Document is the item on the Document tab, but
  # the linked record when a task or event is added to it.
  def quick_capture_linked_record(record, kind)
    owner = record.class.name.underscore == kind.to_s ? record.owner : record
    return nil if owner.nil? || owner.is_a?(User) || owner.is_a?(Symbol) || owner.is_a?(Class)
    return nil if owner.is_a?(Entity) && record.is_a?(Event)

    owner
  end
end
