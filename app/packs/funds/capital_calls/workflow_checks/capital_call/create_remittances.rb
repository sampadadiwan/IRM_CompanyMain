# 1. Create remittances — every commitment in the call's closes with a positive committed amount has
# a remittance (generated calls; the generator skips zero commitments, and adds remittances for
# commitments admitted later), or the call's remittance uploads have all finished (Upload calls).
# Checked against production data: 180 of the last 200 generated calls pass this rule; the rest
# genuinely lack remittances (design Decision 13). After a figures change, the evaluator also needs a
# "recomputed" marker newer than the change — fresh_since is the oldest remittance so that only the
# marker (Recompute Call) can satisfy it.
#
# Generate Remittances creates missing remittances; Recompute Call only recalculates existing ones (it
# never created any, whatever this step used to say). When some remittances exist and some are missing
# — an investor deliberately left out of the call — the failure is reviewable: a person may accept it
# with a reason, until a new remittance is created, a missing commitment changes, or the call's figures change.
# Worked examples H2, E21 — openspec/changes/archive/2026-10-02-capital-call-journey/design.md#worked-examples
# Worked examples H1–H6, E1–E14 — openspec/changes/capital-call-journey-fixes/business-rules.md
module WorkflowChecks
  module CapitalCall
    class CreateRemittances < WorkflowChecks::Base
      include Support

      self.key = "capital_call.create_remittances"
      self.label = "Create remittances"
      self.workflowable_type = "CapitalCall"
      # What the step popup says (journey_step_info): what to do, why the step exists, and what
      # completing it changes — including whether anyone outside the team is emailed
      self.how = "Generated calls: Generate Remittances (Actions menu) creates missing remittances; Recompute Call recalculates existing ones after the call's figures change. " \
                 "If an investor is deliberately left out, Mark reviewed with a reason. Upload calls: upload the remittance sheet from the Remittances tab."
      self.why = "Everything after this (notices, emails, payments) runs per remittance, so a missing one means an investor is never called."
      self.effects = "Each investor's remittance (amount and fees) appears on the Remittances tab. No emails are sent."
      # A shortfall someone accepted (some created, some missing) may be reviewed (E2: and while the step waits
      # for Recompute Call after a figures edit, the panel says Mark reviewed comes after it)
      self.reviewable_failures = true

      def call(call)
        call.call_basis == "Upload" ? uploaded(call) : generated(call)
      end

      # H5, E2, E14 — after a figures edit the step waits for Recompute Call (it recalculates every
      # remittance and records the "recomputed" marker the stale step needs)
      def refresh_action(call)
        { label: "Recompute Call", path: call_path(call), target: RECOMPUTE_BTN }
      end

      # E14 — only generated calls can have a reviewable shortfall; an upload call's failures never are, so it
      # keeps the plain stale message (no "Mark reviewed is available after …")
      def reviewable_for?(call)
        call.call_basis != "Upload"
      end

      private

      def generated(call)
        # H13 (capital-call-excluded-investors) — investors excluded from the call are never expected; the
        # participants also need a folio commitment, the only ones a remittance can be saved for
        expected_count = call.participating_commitments.count
        missing = call.missing_remittance_commitments.count
        if expected_count.zero? || missing.positive?
          created = expected_count - missing
          # H1 some created, some missing: reviewable, until a newer remittance appears (H2, E9) or a missing
          # commitment changes — a new joiner without a remittance, or one whose amount became positive (E24);
          # edits to investors who have a remittance don't count (E25). E4 none created yet (generation running
          # or failed) is never reviewable. H4 the button creates them.
          return fail_with(message: "#{created} of #{expected_count} remittances created",
                           action_label: "Generate Remittances", action_path: call_path(call), action_target: GENERATE_REMITTANCES_BTN,
                           reviewable: created.positive? && missing.positive?,
                           changed_at: (shortfall_changed_at(call) if created.positive?))
        end

        done(call, "#{remittances(call).count} remittances created")
      end

      # Upload calls have no generator, so the way forward is the import page itself — the button goes
      # straight there rather than to the Remittances tab's Upload / Download menu
      def uploaded(call)
        unless remittances(call).exists?
          return fail_with(message: "No remittances uploaded yet", action_label: "Upload Remittances",
                           action_path: upload_remittances_path(call))
        end

        uploads = ::ImportUpload.where(id: remittances(call).where.not(import_upload_id: nil).select(:import_upload_id))
        return fail_with(message: "Remittance upload in progress") if uploads.where(status: nil).where("processed_row_count < total_rows_count").exists?(created_at: 1.day.ago..)
        # A failed row only counts in failed_row_count — the upload still ends "Completed"
        # (capital-distribution-journey code review)
        if uploads.where.not(status: [nil, "", "Completed"]).or(uploads.where(failed_row_count: 1..)).exists?
          # Re-importing is the fix; the import page lists the earlier upload's errors
          return fail_with(message: "Remittance upload failed — fix and re-import", action_label: "Upload Remittances",
                           action_path: upload_remittances_path(call))
        end

        done(call, "#{remittances(call).count} remittances uploaded")
      end

      # The newest change behind a shortfall: the latest remittance, or the latest edit to a commitment still
      # missing one (created_at moves with updated_at, so a new joiner counts). A deletion moves neither (E1).
      def shortfall_changed_at(call)
        [remittances(call).maximum(:created_at), call.missing_remittance_commitments.maximum("capital_commitments.updated_at")].compact.max
      end

      def done(call, message)
        pass(message:, passed_since: remittances(call).maximum(:created_at), fresh_since: remittances(call).minimum(:created_at))
      end
    end
  end
end
