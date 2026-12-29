# ① One step in describing a loan: the first draft, an answer, a correction in words, a known figure, an edit. The list
# of them is the draft's history; nothing is deleted when a step is undone (H46).
#   changes_offered — { options: [{summary, changes: [{path, before, after}]}], question_id, figure: {which, cents} }
#   terms_before    — LoanTermsDraft#snapshot from just before it was applied
# Worked examples H44–H46, E39–E41, X27 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
class LoanTermsRound < ApplicationRecord
  KINDS = { "draft" => "First draft", "answer" => "Question answered", "nudge" => "Correction in words", "figure" => "Known figure",
            "edit" => "Term typed", "confirm" => "Assumption confirmed" }.freeze
  STATUSES = { "running" => "Working", "proposed" => "Waiting for you", "applied" => "Applied", "declined" => "Declined", "undone" => "Undone",
               "failed" => "Didn’t work", "no_match" => "No reading matched" }.freeze
  MAX_INPUT = 2_000
  # Twice the AI's time limit and some more: a round older than this was left behind by a stopped job
  GIVE_UP_AFTER = 3.minutes
  self.filter_attributes += %i[input changes_offered terms_before]

  belongs_to :entity
  belongs_to :loan_terms_draft, inverse_of: :rounds
  belongs_to :user
  attr_readonly :entity_id, :loan_terms_draft_id, :round_no, :kind

  validates :kind, inclusion: { in: KINDS.keys }
  validates :status, inclusion: { in: STATUSES.keys }
  validates :input, length: { maximum: MAX_INPUT, message: "is longer than 2,000 characters" }

  def running? = status == "running" && created_at > GIVE_UP_AFTER.ago
  def abandoned? = status == "running" && !running?
  def options = Array(changes_offered.to_h["options"])
  def question_id = changes_offered.to_h["question_id"]
  def figure = changes_offered.to_h["figure"]
end
