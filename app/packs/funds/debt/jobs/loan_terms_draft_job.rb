# ① Runs one AI round of a described loan and keeps the result: the first draft is applied, a correction only proposed.
# Never retried: a round costs money, and the person can ask again. Whatever goes wrong, the terms stay as they were.
# Worked examples H41, H44, E37, X27, X30, X31 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanTermsDraftJob < ApplicationJob
  queue_as :default
  discard_on StandardError

  FAILED = "Drafting didn't work. Your description is saved".freeze

  def perform(round_id)
    round = LoanTermsRound.find_by(id: round_id)
    # Done already, or given up on
    return unless round&.running?

    draft = round.loan_terms_draft
    # X30: asked again here, in case the agent was switched off or the person's access ended meanwhile
    return fail_round(draft, round, "Describe in words was switched off") unless LoanTermsDraftPolicy.new(round.user, draft).draft?

    round.kind == "draft" ? first_draft(draft, round) : propose(draft, round)
  rescue LoanTermSheetText::Unreadable => e
    # E37
    fail_round(draft, round, e.message)
  rescue StandardError => e
    # X31. Only the kind of error: its message can hold the text or the reply
    Rails.logger.warn("[LoanTermsDraftJob] round #{round_id} failed: #{e.class}")
    fail_round(draft, round, FAILED) if round
  end

  private

  def first_draft(draft, round)
    attributes = LoanTermsDrafter.call(draft)
    finish(draft, round) do
      round.update!(status: "applied")
      draft.update!(attributes.merge(status: "ready", current_round_no: round.round_no, failure_reason: nil))
    end
  end

  def propose(draft, round)
    options = LoanTermsReviser.call(draft, round)
    finish(draft, round) do
      # X27: nothing gives the figure, or nothing would change
      round.update!(status: options.any? ? "proposed" : "no_match", changes_offered: round.changes_offered.to_h.merge("options" => options))
      draft.update!(failure_reason: nil)
    end
  end

  # A round given up on while the AI was still answering is left alone
  def finish(draft, round)
    draft.with_lock { yield if round.reload.running? }
  end

  def fail_round(draft, round, reason)
    draft.with_lock do
      next unless round.reload.status == "running"

      round.update!(status: "failed")
      # A correction that failed leaves the terms usable; a first draft that failed has none
      draft.update!(failure_reason: reason, status: round.kind == "draft" ? "failed" : draft.status)
    end
  end
end
