# 6. Approve distribution — the distribution is approved. There is no approved_at column, so the
# pass time comes from the audit that set approved (as for capital calls).
# Worked examples H5 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
module WorkflowChecks
  module CapitalDistribution
    class ApproveDistribution < WorkflowChecks::Base
      include Support

      self.key = "capital_distribution.approve_distribution"
      self.label = "Approve distribution"
      self.workflowable_type = "CapitalDistribution"
      # What the step popup says (journey_step_info): what to do, why the step exists, and what
      # completing it changes — including whether anyone outside the team is emailed
      self.how = "Click Approve (needs the Approver role)."
      self.why = "Approval locks the distribution's figures before money and emails go out."
      self.effects = "The distribution is approved, so payments can be completed and investors emailed. No emails are sent."

      def call(dist)
        unless dist.approved
          return fail_with(message: not_approved_message(dist), action_label: "Approve",
                           action_path: distribution_path(dist), action_target: APPROVE_BTN,
                           # H9, H10 — the panel shows this viewer's own approve options (capital-call-journey-fixes)
                           approval_step: true)
        end

        pass(message: "Distribution approved", passed_since: approved_at(dist))
      end

      private

      # E24 / E25 (M13) — with maker–checker on, say that the approver must be someone who did not prepare it;
      # off, today's words
      def not_approved_message(dist)
        message = "The distribution is not approved yet"
        dist.maker_checker_on? ? "#{message} — it needs an approver who did not prepare it" : message
      end

      # The latest audit that switched approved on (audits are indexed by auditable)
      def approved_at(dist)
        dist.audits.where(action: "update").order(created_at: :desc).limit(20)
            .find { |a| Array(a.audited_changes["approved"]).last == true }&.created_at
      end
    end
  end
end
