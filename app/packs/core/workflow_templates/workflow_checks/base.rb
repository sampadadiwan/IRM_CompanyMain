# A check answers one question about a workflowable record's data, e.g. "is every call notice
# approved?". It only reads: it never writes, sends email, looks at other steps, or knows where
# the workflow is. The evaluator decides what the answer means.
#
# Subclasses declare their key, a label for the step editor, and the workflowable type they apply
# to (nil = any type), then implement #call(record) returning a WorkflowChecks::Result.
module WorkflowChecks
  class Base
    class_attribute :key, :label, :workflowable_type, instance_writer: false

    # A closing check: when it passes, every earlier step not yet done (or n/a) is shown as n/a with
    # closing_note, so the journey can complete (e.g. a KYC verified before every task was done).
    # Steps already passed keep their ✓; no sign-off is cleared. Off by default.
    # Worked examples E6, E11 — openspec/changes/investor-kyc-journey/design.md#worked-examples
    class_attribute :closes_journey, instance_writer: false, default: false
    class_attribute :closing_note, instance_writer: false, default: "Done without this step"

    # The step popup's copy (JourneyHelper#journey_step_info), one sentence each:
    #   how     — what the user does to complete the step
    #   why     — why the step exists
    #   effects — what completing it changes, and whether investors are emailed (say so either way)
    # Fixed text, so it never describes live data — the popup's status and team notifications come
    # from the step itself. Only checks that decide a step need them; skip checks leave them nil.
    class_attribute :how, :why, :effects, instance_writer: false

    # A check whose failing results may be marked reviewable (Result.fail(reviewable: true)). Besides letting
    # a person accept such a failure, it tells the evaluator to treat the step as stale first while it waits
    # for its refresh_action, so no review is offered then and the panel says "Mark reviewed is available
    # after <refresh action>". Off by default: every other check keeps today's behaviour.
    # Worked examples E2, H5 — openspec/changes/capital-call-journey-fixes/business-rules.md
    class_attribute :reviewable_failures, instance_writer: false, default: false

    # Whether the daily job may email the step's owner while this step is waiting. Override to stay quiet when
    # there is nothing for staff to chase; the step still shows as waiting on screen.
    def remind?(_record)
      true
    end

    # Returns a WorkflowChecks::Result for the record
    def call(_record)
      raise NotImplementedError, "#{self.class.name} must implement #call(record)"
    end

    # The action that renews this check's evidence after the step was invalidated (e.g. Recompute Call), as
    # { label:, path:, target: } — the panel's button while the step is stale. nil (the default) keeps the
    # button the check's own result offers. Worked examples H5, E12, E14 —
    # openspec/changes/capital-call-journey-fixes/business-rules.md
    def refresh_action(_record)
      nil
    end

    # Whether this record's failures may ever be reviewed (reviewable_failures, unless a check narrows it):
    # decides the stale-first order and the "available after" note. E14 — an upload call never is.
    def reviewable_for?(_record)
      reviewable_failures
    end

    private

    # Shorthands so subclasses read naturally
    def pass(**) = WorkflowChecks::Result.pass(**)
    def fail_with(**) = WorkflowChecks::Result.fail(**)
  end
end
